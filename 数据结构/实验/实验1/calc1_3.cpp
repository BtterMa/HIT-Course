#include <iostream>
#include <fstream>
#include <string>
#include <cmath>
#include <regex>

using namespace std;

// ================= 分数 =================
long long gcd(long long a, long long b) {
    a = abs(a); b = abs(b);
    while (b != 0) {
        long long temp = b;
        b = a % b;
        a = temp;
    }
    return a;
}//最大公约

struct Fraction {
    long long num; 
    long long den; 

    void simplify() {//约分
        if (den == 0) return;
        if (den < 0) { num = -num; den = -den; }
        long long g = gcd(num, den);
        if (g > 1) { num /= g; den /= g; }
        if (num == 0) den = 1;
    }
};

Fraction addFrac(Fraction a, Fraction b) {//模拟的加法
    Fraction res = {a.num * b.den + b.num * a.den, a.den * b.den};
    res.simplify();
    return res;
}

Fraction mulFrac(Fraction a, Fraction b) {//模拟的乘法
    Fraction res = {a.num * b.num, a.den * b.den};
    res.simplify();
    return res;
}

// ================= 沾边 =================
typedef struct PolyNode* PP;
struct PolyNode {
    Fraction coef;
    int expon;
    PP next;
};

void InsertSorted(PP &head, Fraction c, int e) {//降序
    if (c.num == 0) return;
    PP *p = &head;
    while (*p != NULL && (*p)->expon > e) {
        p = &((*p)->next);
    }
    if (*p != NULL && (*p)->expon == e) {
        (*p)->coef = addFrac((*p)->coef, c);
        if ((*p)->coef.num == 0) {
            PP temp = *p;
            *p = temp->next;
            delete temp;
        }
    } else {
        PP newNode = new PolyNode{c, e, *p};
        *p = newNode;
    }
}

void ClearPoly(PP &P) {
    while (P) {
        PP temp = P;
        P = P->next;
        delete temp;
    }
}

// ================= 运算 =================

PP AddPoly(PP P1, PP P2) {
    PP res = NULL;
    for (PP p = P1; p != NULL; p = p->next) 
    {
        InsertSorted(res, p->coef, p->expon);
    }
    for (PP p = P2; p != NULL; p = p->next)
    {
        InsertSorted(res, p->coef, p->expon);
    }
    return res;
}

PP SubPoly(PP P1, PP P2) {
    PP res = NULL;
    for (PP p = P1; p != NULL; p = p->next) {InsertSorted(res, p->coef, p->expon);}
    for (PP p = P2; p != NULL; p = p->next) {
        Fraction negCoef = {-p->coef.num, p->coef.den};
        InsertSorted(res, negCoef, p->expon);
    }
    return res;
}

PP MulPoly(PP P1, PP P2) {
    PP res = NULL;
    for (PP p1 = P1; p1 != NULL; p1 = p1->next) {
        for (PP p2 = P2; p2 != NULL; p2 = p2->next) {
            InsertSorted(res, mulFrac(p1->coef, p2->coef), p1->expon + p2->expon);
        }
    }
    return res;
}

PP Derivation(PP P, int k) {
    if (k < 0) return NULL;
    if (k == 0) {
        PP res = NULL;
        for (PP p = P; p != NULL; p = p->next){
             InsertSorted(res, p->coef, p->expon);
        }
        return res;
    }
    PP res = NULL;
    for (PP p = P; p != NULL; p = p->next) {
        if (p->expon >= k) {
            Fraction c = p->coef;
            for (int i = 0; i < k; i++) {
                c = mulFrac(c, {(long long)p->expon - i, 1});
            }
            InsertSorted(res, c, p->expon - k);
        }
    }
    return res;
}

// =================输入输出=================

void PrintPoly(PP head, ostream& os = cout) {
    if (!head) { os << "0"; return; }
    bool first = true;
    for (PP p = head; p; p = p->next) {
        if (!first && p->coef.num > 0) os << " + ";
        if (p->coef.num < 0) os << (first ? "-" : " - ");
        
        long long n = abs(p->coef.num), d = p->coef.den;
        if (n != 1 || p->expon == 0 || d != 1) {
            os << n;
            if (d != 1) os << "/" << d;
        }
        if (p->expon > 0) {
            os << "x";
            if (p->expon > 1) os << "^" << p->expon;
        }
        first = false;
    }
}

PP ReadPoly(const string& filename) {
    ifstream fin(filename);
    if (!fin) return NULL; 
    //紧凑的读取全部内容
    string content((istreambuf_iterator<char>(fin)), {});

    regex reg("([+-]?[0-9/]*)(x(?:\\^(\\d+))?)?");
    auto begin = sregex_iterator(content.begin(), content.end(), reg);
    auto end = sregex_iterator();

    PP head = NULL;
    for (auto i = begin; i != end; ++i) {
        smatch m = *i;
        if (m[1].str().empty() && m[2].str().empty()) continue;

        // 解析系数
        Fraction c = {1, 1};
        string s_coef = m[1].str();
        if (s_coef == "+" || s_coef.empty()) c = {1, 1};
        else if (s_coef == "-") c = {-1, 1};
        else {
            size_t slash = s_coef.find('/');
            if (slash != string::npos) {
                c.num = stoll(s_coef.substr(0, slash));
                c.den = stoll(s_coef.substr(slash + 1));
            } else {
                c.num = stoll(s_coef);
                c.den = 1;
            }
        }
        c.simplify();

        int e = 0;
        if (!m[2].str().empty())
            e = m[3].str().empty() ? 1 : stoi(m[3].str());

        InsertSorted(head, c, e);
    }

    return head;
}

// =================主=================
int main() {
    system("chcp 65001 > nul");//中文编码问题看这里。

    PP P1 = ReadPoly("in1.txt");
    PP P2 = ReadPoly("in2.txt");

    if (!P1 || !P2) {
        cout << "无法读取 in1.txt 或 in2.txt！" << endl;
        return 1;
    }

    int choice;
    while (true) {
        cout << "当前 P1: "; PrintPoly(P1); cout << endl;
        cout << "当前 P2: "; PrintPoly(P2); cout << endl;
        cout << "------------------------------------------------" << endl;
        cout << " 1. 加法 (P1 + P2)" << endl;
        cout << " 2. 减法 (P1 - P2)" << endl;
        cout << " 3. 乘法 (P1 * P2)" << endl;
        cout << " 4. P1 求导" << endl;
        cout << " 5. P2 求导" << endl;
        cout << " 6. 重新读取文件" << endl;
        cout << " 0. 退出" << endl;
        cout << "请选择操作: ";
        
        if (!(cin >> choice)) {
            cin.clear();
            cin.ignore(1000, '\n');
            continue;
        }

        if (choice == 0) break;

        PP result = NULL;
        string opName = "";

        switch (choice) {
            case 1:
                result = AddPoly(P1, P2);
                opName = "P1 + P2";
                break;
            case 2:
                result = SubPoly(P1, P2);
                opName = "P1 - P2";
                break;
            case 3:
                result = MulPoly(P1, P2);
                opName = "P1 * P2";
                break;
            case 4: {
                int k;
                cout << "请输入 P1 求导阶数: "; cin >> k;
                result = Derivation(P1, k);
                opName = "P1 的 " + to_string(k) + " 阶导数";
                break;
            }
            case 5: {
                int k;
                cout << "请输入 P2 求导阶数: "; cin >> k;
                result = Derivation(P2, k);
                opName = "P2 的 " + to_string(k) + " 阶导数";
                break;
            }
            case 6:
                ClearPoly(P1); ClearPoly(P2);
                P1 = ReadPoly("in1.txt");
                P2 = ReadPoly("in2.txt");
                cout << "文件已重新加载" << endl;
                continue;
            default:
                cout << "无效" << endl;
                continue;
        }

        if (result || choice <= 5) {
            cout << "\n>>> 计算结果 [" << opName << "]: " << endl;
            PrintPoly(result);
            cout << endl;

            ofstream fout("out.txt", ios::app); // 追加
            if (fout.is_open()) {
                fout << opName << " = ";
                PrintPoly(result, fout);
                fout << "\n--------------------\n";
                fout.close();
                cout << "(结果已追加至 out.txt)" << endl;
            }
            ClearPoly(result); // 用完释放！
        }
    }

    ClearPoly(P1);
    ClearPoly(P2);
    cout << "程序已退出。" << endl;
    return 0;
}