#include<iostream>
#include<iomanip>
#include<fstream>
using namespace std;

#define inf 99999        
#define Numvertices 20   

typedef struct {
    int vertex[Numvertices];                
    int edge[Numvertices][Numvertices];     
    int n;  
    int e;  
} Graph;

// 从文件读入图
void CreatGraph(Graph *G) {
    ifstream file("Graph.txt");
    if (!file) {
        cout << "文件打开失败！" << endl;
        return;
    }

    file >> G->n;
    file >> G->e;

    // 初始化邻接矩阵
    for (int i = 0; i < G->n; ++i)
        for (int j = 0; j < G->n; ++j)
            G->edge[i][j] = inf;
    for (int i = 0; i < G->n; ++i)
        G->edge[i][i] = 0;

    for (int i = 0; i < G->n; ++i)
        file >> G->vertex[i];

    for (int i = 0; i < G->e; i++) {
        int a, b, weight;
        file >> a >> b >> weight;
        G->edge[a][b] = weight;
    }
    file.close();
}

// ---------- Dijkstra ----------
int selectmin(Graph* G, int d[], bool s[]) {
    int temp = inf;
    int w = -1;
    for (int i = 0; i < G->n; i++) {
        if (!s[i] && d[i] < temp) {
            temp = d[i];
            w = i;
        }
    }
    return w;
}

void Dijkstra(Graph *G, int start, int d[], int p[], bool s[]) {
    for (int i = 0; i < G->n; ++i) {
        d[i] = G->edge[start][i];
        s[i] = false;
        p[i] = start;
    }
    s[start] = true;

    for (int i = 0; i < G->n - 1; ++i) {
        int w = selectmin(G, d, s);
        if (w == -1) break; 
        s[w] = true;
        for (int v = 0; v < G->n; ++v) {
            if (!s[v] && d[w] != inf && G->edge[w][v] != inf) {
                if (d[w] + G->edge[w][v] < d[v]) {
                    d[v] = d[w] + G->edge[w][v];
                    p[v] = w;
                }
            }
        }
    }
}

void printroad(Graph* G, int start, int d[], int p[]) {
    for (int i = 0; i < G->n; ++i) {
        cout << start << "->" << i << ":" << endl;
        if (i == start) {
            cout << "路径：" << start << "->" << start << endl;
            cout << "距离：0" << endl << endl;
            continue;
        }
        if (d[i] == inf) {
            cout << "无路径！" << endl << endl;
            continue;
        }
        // 回溯路径
        int temp = i;
        int r[Numvertices], j = 0;
        while (temp != start) {
            r[j++] = temp;
            temp = p[temp];
        }
        r[j++] = start;
        cout << "路径：";
        while (j--) {
            cout << r[j];
            if (j != 0) cout << "->";
        }
        cout << endl;
        cout << "距离：" << d[i] << endl << endl;
    }
}

// ---------- Floyd  ----------
void Floyd(int d[][Numvertices], Graph* G, int p[][Numvertices]) {
    // 初始化俩矩阵
    for (int i = 0; i < G->n; ++i) {
        for (int j = 0; j < G->n; ++j) {
            d[i][j] = G->edge[i][j];
            p[i][j] = -1;
        }
    }

    for (int k = 0; k < G->n; k++)
        for (int i = 0; i < G->n; ++i)
            for (int j = 0; j < G->n; j++)
                if (d[i][k] != inf && d[k][j] != inf && d[i][k] + d[k][j] < d[i][j]) {
                    d[i][j] = d[i][k] + d[k][j];
                    p[i][j] = k;  
                }
}

// 递归打印路径
void printpath(int p[][Numvertices], int i, int j) {
    int k = p[i][j];
    if (k == -1) return;
    printpath(p, i, k);
    cout << k << "->";
    printpath(p, k, j);
}

void PrintAllFloyd(Graph* G, int d[][Numvertices], int p[][Numvertices]) {
    // 距离矩阵
    cout << "最短距离矩阵：" << endl;
    for (int i = 0; i < G->n; i++) {
        for (int j = 0; j < G->n; j++) {
            if (d[i][j] == inf) cout << setw(6) << "inf";
            else cout << setw(6) << d[i][j];
        }
        cout << endl;
    }
    // 路径矩阵
    cout << "\n路径矩阵(-1表示直达)：" << endl;
    for (int i = 0; i < G->n; i++) {
        for (int j = 0; j < G->n; j++)
            cout << setw(4) << p[i][j] << " ";
        cout << endl;
    }
    // 每对顶点之间
    cout << "\n所有顶点对最短路径：" << endl;
    for (int i = 0; i < G->n; ++i) {
        for (int j = 0; j < G->n; ++j) {
            if (i != j) {
                cout << i << "->" << j << ":" << endl;
                if (d[i][j] == inf) {
                    cout << "无路径！" << endl << endl;
                    continue;
                }
                cout << "路径：" << i << "->";
                printpath(p, i, j);
                cout << j << endl;
                cout << "距离：" << d[i][j] << endl << endl;
            }
        }
    }
}

void PrintSingleTarget(Graph *G, int d[][Numvertices], int p[][Numvertices]) {
    int c;
    cout << "请输入终点c（0 ~ " << G->n-1 << "）：";
    cin >> c;
    if (c < 0 || c >= G->n) {
        cout << "终点无效！" << endl;
        return;
    }
    cout << endl;
    for (int i = 0; i < G->n; ++i) {
        if (i == c) continue; // 起点等于终点，单独处理
        cout << i << "->" << c << ":" << endl;
        if (d[i][c] == inf) {
            cout << "无路径！" << endl << endl;
            continue;
        }
        cout << "路径：" << i << "->";
        printpath(p, i, c);
        cout << c << endl;
        cout << "距离：" << d[i][c] << endl << endl;
    }
}

void PrintSinglePair(Graph *G, int d[][Numvertices], int p[][Numvertices]) {
    int u, v;
    cout << "请输入起点u和终点v（0 ~ " << G->n-1 << "）：";
    cin >> u >> v;
    if (u < 0 || u >= G->n || v < 0 || v >= G->n) {
        cout << "顶点无效！" << endl;
        return;
    }
    cout << endl;
    // u -> v
    cout << u << "->" << v << ":" << endl;
    if (d[u][v] == inf) cout << "无路径！" << endl;
    else {
        cout << "路径：" << u << "->";
        printpath(p, u, v);
        cout << v << endl;
        cout << "距离：" << d[u][v] << endl;
    }
    cout << endl;
    // v -> u
    cout << v << "->" << u << ":" << endl;
    if (d[v][u] == inf) cout << "无路径！" << endl;
    else {
        cout << "路径：" << v << "->";
        printpath(p, v, u);
        cout << u << endl;
        cout << "距离：" << d[v][u] << endl;
    }
    cout << endl;
}

// ---------- 主菜单 ----------
void test() {
    Graph *G = new Graph;
    CreatGraph(G);
    if (G->n == 0) {
        cout << "图为空，程序退出。" << endl;
        delete G;
        return;
    }

    while (true) {
        cout << "\n===== 最短路径算法 =====" << endl;
        cout << "1. Dijkstra 单源最短路径" << endl;
        cout << "2. Floyd 所有顶点对最短路径" << endl;
        cout << "3. 单目标：所有点到指定终点" << endl;
        cout << "4. 单点对：u到v、v到u路径" << endl;
        cout << "0. 退出程序" << endl;
        cout << "========================" << endl;
        int mode;
        cout << "请选择功能：";
        cin >> mode;

        if (mode == 0) {
            cout << "程序已退出！" << endl;
            break;
        }

        switch (mode) {
            case 1: {
                int start;
                cout << "请输入源点（0 ~ " << G->n-1 << "）：";
                cin >> start;
                if (start < 0 || start >= G->n) {
                    cout << "源点无效！" << endl;
                    break;
                }
                int d[Numvertices], p[Numvertices];
                bool s[Numvertices];
                Dijkstra(G, start, d, p, s);
                printroad(G, start, d, p);
                break;
            }
            case 2: {
                int d[Numvertices][Numvertices], p[Numvertices][Numvertices];
                Floyd(d, G, p);
                PrintAllFloyd(G, d, p);
                break;
            }
            case 3: {
                int d[Numvertices][Numvertices], p[Numvertices][Numvertices];
                Floyd(d, G, p);
                PrintSingleTarget(G, d, p);
                break;
            }
            case 4: {
                int d[Numvertices][Numvertices], p[Numvertices][Numvertices];
                Floyd(d, G, p);
                PrintSinglePair(G, d, p);
                break;
            }
            default:
                cout << "输入错误，请重新选择！" << endl;
        }
    }
    delete G;
}

int main() {
    test();
    return 0;
}