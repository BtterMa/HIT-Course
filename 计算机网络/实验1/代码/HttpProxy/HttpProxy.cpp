#define WIN32_LEAN_AND_MEAN
#define _WINSOCK_DEPRECATED_NO_WARNINGS
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <process.h>
#include <string>
#include <sstream>
#include <fstream>
#include <iostream>
#include <functional>
#include <mutex>
#include <cctype>
#include <cstdlib>

#pragma comment(lib, "Ws2_32.lib")
using namespace std;
//http://info.cern.ch/
// 实验配置：禁用一个用户 IP，屏蔽一个网站，引导一个网站。
const int ProxyPort = 10240;
const string BlockedUserIp = "127.0.0.2";  
const string BlockedHost = "www.hit.edu.cn";

struct CacheEntry {
    string modified;
    string response;
};
mutex CacheMutex;
mutex LogMutex;

// 每个请求打印一行，并避免多线程把输出混在一起。
void LogRequest(const string& method, const string& url, const string& result) {
    lock_guard<mutex> lock(LogMutex);
    cout << result << " | " << method << " " << url << endl;
}

string Lower(string text) {
    for (size_t i = 0; i < text.size(); ++i)
        text[i] = (char)tolower((unsigned char)text[i]);
    return text;
}

// 只在请求头或响应头中查找
string GetHeader(const string& message, const string& name) {
    istringstream lines(message.substr(0, message.find("\r\n\r\n")));
    string line;
    getline(lines, line);  // 跳过请求行或状态行
    while (getline(lines, line)) {
        if (!line.empty() && line.back() == '\r') line.pop_back();
        size_t colon = line.find(':');
        if (colon == string::npos || Lower(line.substr(0, colon)) != Lower(name))
            continue;
        size_t start = line.find_first_not_of(" \t", colon + 1);
        if (start == string::npos) return "";
        size_t end = line.find_last_not_of(" \t");
        return line.substr(start, end - start + 1);
    }
    return "";
}

// value 为空表示删除该字段，否则替换或添加。
void SetHeader(string& request, const string& name, const string& value) {
    size_t pos = request.find("\r\n") + 2;
    while (pos < request.find("\r\n\r\n") + 2) {
        size_t end = request.find("\r\n", pos);
        size_t colon = request.find(':', pos);
        if (colon < end && Lower(request.substr(pos, colon - pos)) == Lower(name))
            request.erase(pos, end + 2 - pos);
        else
            pos = end + 2;
    }
    if (!value.empty())
        request.insert(request.find("\r\n\r\n"), "\r\n" + name + ": " + value);
}

bool SendAll(SOCKET socket, const string& data) {
    size_t sent = 0;
    while (sent < data.size()) {
        int count = data.size() - sent > 8192 ? 8192 : (int)(data.size() - sent);
        int n = send(socket, data.data() + sent, count, 0);
        if (n <= 0) return false;
        sent += n;
    }
    return true;
}

void SendReply(SOCKET client, const string& status, const string& body,
               const string& extra = "") {
    SendAll(client, "HTTP/1.1 " + status + "\r\n" + extra +
        "Content-Type: text/plain; charset=utf-8\r\nContent-Length: " +
        to_string(body.size()) + "\r\nConnection: close\r\n\r\n" + body);
}

// TCP 一次 recv 不保证收到完整报文，所以需要循环接收。
bool ReceiveMore(SOCKET socket, string& message) {
    char buffer[8192];
    int n = recv(socket, buffer, sizeof(buffer), 0);
    if (n <= 0) return false;
    message.append(buffer, n);
    return true;
}

bool ReadHeader(SOCKET socket, string& message) {
    while (message.find("\r\n\r\n") == string::npos) {
        if (message.size() > 65536 || !ReceiveMore(socket, message)) return false;
    }
    return message.find("\r\n\r\n") <= 65536;
}

bool ReadBytes(SOCKET socket, string& message, size_t total) {
    while (message.size() < total)
        if (!ReceiveMore(socket, message)) return false;
    return true;
}

// Content-Length 使用十进制；分块响应中的块长度使用十六进制。
bool ParseSize(const string& text, size_t& value, bool hexadecimal = false) {
    string digits = hexadecimal ? "0123456789abcdefABCDEF" : "0123456789";
    if (text.empty() || text.find_first_not_of(digits) != string::npos) return false;
    istringstream number(text);
    if (hexadecimal) number >> hex;
    return (bool)(number >> value);
}

// 先收完整请求头，再按 Content-Length 收完 POST 等请求的正文。
bool ReadRequest(SOCKET client, string& request) {
    if (!ReadHeader(client, request)) {//读请求头
        if (!request.empty()) SendReply(client, "400 Bad Request", "Invalid request header.\n");
        return false;
    }
    if (!GetHeader(request, "Transfer-Encoding").empty()) {
        SendReply(client, "501 Not Implemented", "Chunked requests are not supported.\n");
        return false;
    }

    size_t length = 0;
    string lengthText = GetHeader(request, "Content-Length");
    if (!lengthText.empty()) {
        if (!ParseSize(lengthText, length) || length > 10 * 1024 * 1024) {
            SendReply(client, "400 Bad Request", "Invalid or too large Content-Length.\n");
            return false;
        }
        SetHeader(request, "Content-Length", to_string(length));
    }
    if (Lower(GetHeader(request, "Expect")) == "100-continue") {
        if (!SendAll(client, "HTTP/1.1 100 Continue\r\n\r\n")) return false;
        SetHeader(request, "Expect", "");
    }
    size_t total = request.find("\r\n\r\n") + 4 + length;
    if (!ReadBytes(client, request, total)) return false;
    request.resize(total);  // 每个连接处理一个请求
    return true;
}

// 按 HTTP 报文边界接收响应，不能只等待服务器关闭 TCP 连接。
bool ReadResponse(SOCKET server, const string& method, string& response, int& status) {
    size_t bodyStart;
    do {
        if (!ReadHeader(server, response)) return false;
        string protocol;
        istringstream firstLine(response.substr(0, response.find("\r\n")));
        if (!(firstLine >> protocol >> status) ||
            (protocol != "HTTP/1.0" && protocol != "HTTP/1.1") ||
            status < 100 || status > 599 || status == 101) return false;
        bodyStart = response.find("\r\n\r\n") + 4;
        if (status < 200) response.erase(0, bodyStart);  // 跳过 100、103 等临时响应
    } while (status < 200);

    if (method == "HEAD" || status == 204 || status == 304) {
        response.resize(bodyStart);  // 这些响应没有正文，304 的 Content-Length 不是正文长度
        return true;
    }

    string encoding = Lower(GetHeader(response, "Transfer-Encoding"));
    if (!encoding.empty()) {
        if (encoding != "chunked") return false;
        size_t pos = bodyStart;
        while (true) {
            size_t end;
            while ((end = response.find("\r\n", pos)) == string::npos)
                if (!ReceiveMore(server, response)) return false;
            string text = response.substr(pos, end - pos);
            size_t length;
            if (!ParseSize(text.substr(0, text.find(';')), length, true)) return false;
            pos = end + 2;
            if (length == 0) {
                // 最后一块之后可能有附加头字段，直到空行才算完整。
                while (true) {
                    while ((end = response.find("\r\n", pos)) == string::npos)
                        if (!ReceiveMore(server, response)) return false;
                    if (end == pos) {
                        response.resize(end + 2);
                        return true;
                    }
                    pos = end + 2;
                }
            }
            if (length > response.max_size() - pos - 2 ||
                !ReadBytes(server, response, pos + length + 2) ||
                response.compare(pos + length, 2, "\r\n") != 0) return false;
            pos += length + 2;
        }
    }

    string text = GetHeader(response, "Content-Length");
    if (!text.empty()) {
        size_t length;
        if (!ParseSize(text, length) || length > response.max_size() - bodyStart ||
            !ReadBytes(server, response, bodyStart + length)) return false;
        response.resize(bodyStart + length);
        return true;
    }

    // 没有长度、也没有分块编码时，以连接关闭表示正文结束。
    char buffer[8192];
    int n;
    while ((n = recv(server, buffer, sizeof(buffer), 0)) > 0)
        response.append(buffer, n);
    return n == 0;
}

void SetTimeout(SOCKET socket) {
    DWORD timeout = 15000;
    setsockopt(socket, SOL_SOCKET, SO_RCVTIMEO, (const char*)&timeout, sizeof(timeout));
    setsockopt(socket, SOL_SOCKET, SO_SNDTIMEO, (const char*)&timeout, sizeof(timeout));
}

//建立代理到目标网站的 TCP 连接，返回连接的 Socket
SOCKET ConnectServer(const string& host, int port) {
    addrinfo hints = {}, *address = NULL;
    hints.ai_family = AF_INET;
    hints.ai_socktype = SOCK_STREAM;
    //查询目标地址
    if (getaddrinfo(host.c_str(), to_string(port).c_str(), &hints, &address) != 0)
        return INVALID_SOCKET;
    //逐个尝试查询得到的地址
    SOCKET server = INVALID_SOCKET;
    for (addrinfo* p = address; p != NULL; p = p->ai_next) {
        server = socket(p->ai_family, p->ai_socktype, p->ai_protocol);
        if (server == INVALID_SOCKET) continue;
        SetTimeout(server);
        if (connect(server, p->ai_addr, (int)p->ai_addrlen) == 0) break;
        closesocket(server);
        server = INVALID_SOCKET;
    }
    freeaddrinfo(address);
    return server;
}

string CacheFile(const string& url) {
    return "cache/" + to_string(hash<string>()(url)) + ".dat";
}

// 只保存有修改时间的公共资源，避免把用户私有内容当作公共缓存。
bool CanCache(const string& response) {
    string control = Lower(GetHeader(response, "Cache-Control"));
    string vary = Lower(GetHeader(response, "Vary"));
    return !GetHeader(response, "Last-Modified").empty() &&
        GetHeader(response, "Set-Cookie").empty() &&
        GetHeader(response, "Content-Encoding").empty() &&
        control.find("no-store") == string::npos && control.find("private") == string::npos &&
        (vary.empty() || vary == "accept-encoding");
}

bool LoadCache(const string& url, CacheEntry& entry) {//尝试从本地文件读取缓存
    lock_guard<mutex> lock(CacheMutex);
    ifstream file(CacheFile(url), ios::binary);
    string savedUrl;
    if (!getline(file, savedUrl) || savedUrl != url ||
        !getline(file, entry.modified) || entry.modified.empty()) return false;
    ostringstream data;
    data << file.rdbuf();
    entry.response = data.str();
    return entry.response.find("\r\n\r\n") != string::npos && CanCache(entry.response);
}

bool SaveCache(const string& url, const string& modified, const string& response) {
    lock_guard<mutex> lock(CacheMutex);
    ofstream file(CacheFile(url), ios::binary | ios::trunc);
    file << url << '\n' << modified << '\n';
    file.write(response.data(), (streamsize)response.size());
    file.close();
    return file.good();
}

void HandleClient(SOCKET client) {
    string request, method, url, version;
    if (!ReadRequest(client, request)) return;

    istringstream firstLine(request.substr(0, request.find("\r\n")));
    string extra;
    if (!(firstLine >> method >> url >> version) || (firstLine >> extra)) {
        SendReply(client, "400 Bad Request", "Invalid request line.\n");
        return;
    }

    //IP过滤
    sockaddr_in clientAddress = {};
    int size = sizeof(clientAddress);
    if (getpeername(client, (sockaddr*)&clientAddress, &size) != 0) return;
    char ip[INET_ADDRSTRLEN] = {};
    inet_ntop(AF_INET, &clientAddress.sin_addr, ip, sizeof(ip));
    if (BlockedUserIp == ip) {
        LogRequest(method, url, "403 禁止用户 " + string(ip));
        SendReply(client, "403 Forbidden", "Client IP is blocked.\n");
        return;
    }

    //只支持http
    if (method == "CONNECT") {
        SendReply(client, "501 Not Implemented", "This lab supports HTTP only.\n");
        return;
    }
    // 同时接受完整 URL 和带 Host 请求头的 /path 形式。
    if (!url.empty() && url[0] == '/') url = "http://" + GetHeader(request, "Host") + url;
    if (Lower(url.substr(0, 7)) != "http://" ||
        (version != "HTTP/1.0" && version != "HTTP/1.1")) {
        SendReply(client, "400 Bad Request", "An absolute HTTP URL is required.\n");
        return;
    }

    //把 URL 拆成主机、端口和路径
    size_t pathStart = url.find_first_of("/?", 7);
    string authority = url.substr(7, pathStart == string::npos ? string::npos : pathStart - 7);
    string path = pathStart == string::npos ? "/" : url.substr(pathStart);
    if (path[0] == '?') path = "/" + path;
    string host = authority;
    int port = 80;
    size_t colon = authority.find(':');
    if (colon != string::npos) {
        host = authority.substr(0, colon);
        string portText = authority.substr(colon + 1);
        size_t value;
        if (!ParseSize(portText, value) || value < 1 || value > 65535) {
            SendReply(client, "400 Bad Request", "Invalid port.\n");
            return;
        }
        port = (int)value;
    }
    host = Lower(host);
    if (!host.empty() && host.back() == '.') host.pop_back();
    if (host.empty() || host.find_first_of("@[]# \t") != string::npos) {
        SendReply(client, "400 Bad Request", "Missing host.\n");
        return;
    }
    url = "http://" + host + (port == 80 ? "" : ":" + to_string(port)) + path;

    // 网站过滤：匹配指定域名及其子域名。
    string suffix = "." + BlockedHost;
    if (host == BlockedHost || (host.size() > suffix.size() &&
        host.substr(host.size() - suffix.size()) == suffix)) {
        LogRequest(method, url, "403 网站拦截");
        SendReply(client, "403 Forbidden", "Website blocked.\n");
        return;
    }

    //查找代理缓存，准备条件请求
    CacheEntry cached;
    bool isGet = method == "GET";
    bool allowCache = isGet && GetHeader(request, "Range").empty() &&
        GetHeader(request, "Authorization").empty() &&
        Lower(GetHeader(request, "Cache-Control")).find("no-store") == string::npos;
    
    string cacheKey = url;
    string cookie = GetHeader(request, "Cookie");
    if (!cookie.empty()) cacheKey += "|cookie=" + to_string(hash<string>()(cookie));
    if (allowCache) SetHeader(request, "Accept-Encoding", "identity");
    bool hasCache = allowCache && LoadCache(cacheKey, cached);
    if (allowCache) {
        // 有缓存才添加修改时间；统一由代理验证缓存。
        SetHeader(request, "If-Modified-Since", hasCache ? cached.modified : "");
        SetHeader(request, "If-None-Match", "");
    }

    //把请求改成适合发给目标网站的形式
    request.replace(0, request.find("\r\n"), method + " " + path + " " + version);
    SetHeader(request, "Host", authority);
    SetHeader(request, "Proxy-Connection", "");
    SetHeader(request, "Connection", "close");

    //连接网站并发送请求
    SOCKET server = ConnectServer(host, port);
    if (server == INVALID_SOCKET) {
        LogRequest(method, url, "502 连接失败");
        SendReply(client, "502 Bad Gateway", "Cannot connect to server.\n");
        return;
    }
    string response;
    int status = 0;
    bool ok = SendAll(server, request) && ReadResponse(server, method, response, status);
    closesocket(server);
    if (!ok || response.empty()) {
        LogRequest(method, url, "502 响应不完整或超时");
        SendReply(client, "502 Bad Gateway", "Failed to receive server response.\n");
        return;
    }
    SetHeader(response, "Connection", "close");
    SetHeader(response, "Proxy-Connection", "");

    // 原服务器返回 304，说明缓存未变，向浏览器发送完整的缓存响应（200）。
    bool useCache = status == 304 && hasCache;
    // 区分未命中、304 命中、缓存更新。
    string result = to_string(status);
    if (useCache) result += " 命中缓存，返回200";
    else if (allowCache && status == 200) {
        result += hasCache ? " 缓存更新" : " 未命中缓存";
        if (CanCache(response) && response.size() <= 5 * 1024 * 1024) {
            bool saved = SaveCache(cacheKey, GetHeader(response, "Last-Modified"), response);
            result += saved ? "，已保存" : "，保存失败";
        } else {
            result += GetHeader(response, "Last-Modified").empty() ?
                "，无Last-Modified" : "，响应不宜缓存或过大";
            if (hasCache) SaveCache(cacheKey, "", "");  // 旧缓存不再适用于当前响应
        }
    }
    else result += status == 304 ? " 浏览器缓存验证（非代理命中）" : " 转发";

    // 先保存代理缓存，再返回网页，避免浏览器立即刷新时还没保存完。
    string browserResponse = useCache ? cached.response : response;
    if (allowCache) SetHeader(browserResponse, "Cache-Control", "no-store");
    if (!SendAll(client, browserResponse)) result = "发送失败";
    LogRequest(method, url, result);
}

unsigned int __stdcall ProxyThread(void* parameter) {
    SOCKET client = *(SOCKET*)parameter;
    delete (SOCKET*)parameter;
    HandleClient(client);
    closesocket(client);
    _endthreadex(0);
    return 0;
}

int main() {
    SetConsoleOutputCP(CP_UTF8);

    WSADATA data;
    if (WSAStartup(MAKEWORD(2, 2), &data) != 0) return 1;//初始化网络库

    if (!CreateDirectoryA("cache", NULL) && GetLastError() != ERROR_ALREADY_EXISTS) {
        cerr << "无法创建缓存目录" << endl;
        WSACleanup();
        return 1;
    }

    SOCKET listener = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);//创建IPv4、流式、TCP

    sockaddr_in address = {};
    address.sin_family = AF_INET;//地址族
    address.sin_port = htons(ProxyPort);//端口，要监听10240
    address.sin_addr.s_addr = INADDR_ANY;//ANY

    if (listener == INVALID_SOCKET ||
        ::bind(listener, (sockaddr*)&address, (int)sizeof(address)) == SOCKET_ERROR ||//要绑定的 Socket、地址信息、长度
        listen(listener, SOMAXCONN) == SOCKET_ERROR) {//进入监听
        cerr << "启动失败，错误码：" << WSAGetLastError() << endl;
        if (listener != INVALID_SOCKET) closesocket(listener);
        WSACleanup();
        return 1;
    }
    cout << "HTTP 代理已启动，端口：" << ProxyPort << endl;
    char cachePath[MAX_PATH] = {};
    GetFullPathNameA("cache", MAX_PATH, cachePath, NULL);
    cout << "缓存目录：" << cachePath << endl;

    while (true) {
        SOCKET client = accept(listener, NULL, NULL);//取一个浏览器连接请求
        if (client == INVALID_SOCKET) continue;
        SetTimeout(client);//收发超时
		SOCKET* parameter = new SOCKET(client);//堆上保存本次socket
        HANDLE thread = (HANDLE)_beginthreadex(NULL, 0, ProxyThread, parameter, 0, NULL);
        if (thread != NULL) CloseHandle(thread);
        else {
            delete parameter;
            closesocket(client);
        }
    }
}
