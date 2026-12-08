#include <iostream>
#include <fstream>
#include <map>
#include <string>
#include <iomanip>
using namespace std;

//树结点
typedef struct {
    char ch;       
    int weight;   
    int parent;    
    int lchild;    
    int rchild;    
} HTNode, *HuffmanT;

int n;

//初始化哈夫曼树
void InitHT(HuffmanT &T) {
    int m = 2 * n - 1;
    for (int i = 0; i < m; i++) {
        T[i].ch = 0;
        T[i].weight = 0;
        T[i].parent = -1;
        T[i].lchild = -1;
        T[i].rchild = -1;
    }
}

//频率填入
void InputW(HuffmanT &T, map<char, int> &countMap) {
    int i = 0;
    for (auto &pair : countMap) {
        T[i].ch = pair.first;
        T[i].weight = pair.second;
        i++;
    }
}

//选两个权值最小的节点
void SelectMin(HuffmanT T, int end, int *p1, int *p2) {
    int min1 = 99999, min2 = 99999;
    *p1 = *p2 = 0;

    for (int i = 0; i <= end; i++) {
        if (T[i].parent == -1) {
            if (T[i].weight < min1) {
                min2 = min1;
                *p2 = *p1;
                min1 = T[i].weight;
                *p1 = i;
            } else if (T[i].weight < min2) {
                min2 = T[i].weight;
                *p2 = i;
            }
        }
    }
}

//构造哈夫曼树
void CreateHT(HuffmanT &T, map<char, int> &countMap) {
    int i, p1, p2;
    InitHT(T);
    InputW(T, countMap);

    int m = 2 * n - 1;
    for (i = n; i < m; i++) {
        SelectMin(T, i - 1, &p1, &p2);

        T[p1].parent = i;
        T[p2].parent = i;
        T[i].lchild = p1;
        T[i].rchild = p2;
        T[i].weight = T[p1].weight + T[p2].weight;
    }
}

//生成哈夫曼编码
void CreateHCode(HuffmanT T, map<char, string> &codeMap) {
    string code;
    int c, p;

    for (int i = 0; i < n; i++) {
        code = "";
        c = i;
        while (T[c].parent != -1) {
            p = T[c].parent;
            if (T[p].lchild == c)
                code = "0" + code;
            else
                code = "1" + code;
            c = p;
        }
        codeMap[T[i].ch] = code;
    }
}
string showChar(char c) {
    if (c == ' ') return "' ' (空格)";
    if (c == '\n') return "\\n (换行)";
    return string(1, c);
}



int main() {
    map<char, int> countMap;
    int totalChars = 0;
    char ch;

    //读取文件统计频数
    ifstream fin("input.txt");
    if (!fin) {
        cout << "无法打开 input.txt！" << endl;
        return 1;
    }
    while (fin.get(ch)) {
        countMap[ch]++;
        totalChars++;
    }
    fin.close();

    n = countMap.size();
    int m = 2 * n - 1;// 总结点数
    HuffmanT T = new HTNode[m];

    //构建哈夫曼树
    CreateHT(T, countMap);

    //生成编码
    map<char, string> codeMap;
    CreateHCode(T, codeMap);

    cout << "=== 1. 字符频率 ===" << endl;
    for (int i = 0; i < n; i++)
        cout << showChar(T[i].ch) << " : " << T[i].weight << endl;

    //输出编码
    cout << "\n=== 2. 哈夫曼编码 ===" << endl;
    for (auto &pair : codeMap)
        cout << showChar(pair.first) << " : " << pair.second << endl;

    //编码
    ifstream fin2("input.txt");
    ofstream fout("encode.txt");
    string encodeResult = "";
    while (fin2.get(ch)) encodeResult += codeMap[ch];
    fout << encodeResult;
    fin2.close(); fout.close();
    cout << "\n编码完成：encode.txt" << endl;

    //算压缩率
    int ori = totalChars * 8;
    int com = encodeResult.size();
    double rate = (double)com / ori * 100;
    cout << "\n=== 3. 压缩效率 ===" << endl;
    cout << "原始：" << ori << endl;
    cout << "压缩：" << com << endl;
    cout << "压缩率：" << fixed << setprecision(2) << rate << "%" << endl;

    //译码
    ofstream foutDec("decode.txt");
    int root = 2 * n - 2;
    int cur = root;
    for (char bit : encodeResult) {
        if (bit == '0') cur = T[cur].lchild;
        else cur = T[cur].rchild;

        if (T[cur].lchild == -1 && T[cur].rchild == -1) {
            foutDec << T[cur].ch;
            cur = root;
        }
    }
    foutDec.close();
    cout << "\n译码完成：decode.txt" << endl;

    //验证
    ifstream f1("input.txt"), f2("decode.txt");
    char c1, c2;
    bool ok = true;
    while (f1.get(c1) && f2.get(c2)) if (c1 != c2) ok = false;
    if (ok && !f1.get(c1) && !f2.get(c2)) cout << "\n译码与原文一致！" << endl;
    else cout << "\n不一致！" << endl;

    delete[] T;
    return 0;
}