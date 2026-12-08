#include <iostream>
#include <vector>
#include <fstream>
#include <chrono>
#include <cstdlib>
#include <ctime>
#include <string>
#include <iomanip>

using namespace std;
const int REPEAT = 100;
const int PRINT_LIMIT = 100; 

// 数组打印函数
void PrintArray(const vector<int>& a, const string& name) {
    cout << name << ": ";
    int cnt = min((int)a.size(), PRINT_LIMIT);
    for (int i = 0; i < cnt; ++i) {
        cout << setw(4) << a[i];
    }
    if (a.size() > PRINT_LIMIT) cout << " ... (数据过多，省略显示)";
    cout << endl;
}

/* ================= 插入排序 ================= */
void InsertSort(vector<int>& a) {
    int n = a.size();
    for (int i = 1; i < n; ++i) {
        int key = a[i];
        int j = i - 1;
        while (j >= 0 && a[j] > key) {
            a[j + 1] = a[j];
            j--;
        }
        a[j + 1] = key;
    }
}

/* ================= 归并排序 ================= */
void Merge(vector<int>& a, int left, int mid, int right, vector<int>& temp) {
    int i = left, j = mid + 1, k = left;
    while (i <= mid && j <= right) {
        if (a[i] <= a[j]) temp[k++] = a[i++];
        else temp[k++] = a[j++];
    }
    while (i <= mid) temp[k++] = a[i++];
    while (j <= right) temp[k++] = a[j++];
    for (int t = left; t <= right; ++t)
        a[t] = temp[t];
}

void MergeSort(vector<int>& a, int left, int right, vector<int>& temp) {
    if (left >= right) return;
    int mid = (left + right) / 2;
    MergeSort(a, left, mid, temp);
    MergeSort(a, mid + 1, right, temp);
    Merge(a, left, mid, right, temp);
}

/* ================= 快速排序 ================= */
int Partition(vector<int>& a, int low, int high) {
    int pivot = a[low];
    while (low < high) {
        while (low < high && a[high] >= pivot) high--;
        a[low] = a[high];
        while (low < high && a[low] <= pivot) low++;
        a[high] = a[low];
    }
    a[low] = pivot;
    return low;
}

void QuickSort(vector<int>& a, int low, int high) {
    if (low < high) {
        int pivot = Partition(a, low, high);
        QuickSort(a, low, pivot - 1);
        QuickSort(a, pivot + 1, high);
    }
}

/* ================= 随机数 ================= */
void GenerateData(vector<int>& data, int n) {
    data.resize(n);
    for (int i = 0; i < n; i++)
        data[i] = rand();
}

/* ================= 文件模式 ================= */
void FileMode() {
    ifstream fin("input.txt");
    if (!fin.is_open()) {
        cout << "文件打开失败。" << endl;
        return;
    }

    int n;
    fin >> n;
    vector<int> data(n);
    for (int i = 0; i < n; i++)
        fin >> data[i];
    fin.close();

    vector<int> temp(n);
//打印
    cout << "\n===== 原始数据（来自 input.txt）=====" << endl;
    PrintArray(data, "原始数组");

    vector<int> a1 = data;
    InsertSort(a1);
    cout << "\n===== 插入排序结果 =====" << endl;
    PrintArray(a1, "排序后");

    vector<int> a2 = data;
    MergeSort(a2, 0, n-1, temp);
    cout << "\n===== 归并排序结果 =====" << endl;
    PrintArray(a2, "排序后");

    vector<int> a3 = data;
    QuickSort(a3, 0, n-1);
    cout << "\n===== 快速排序结果 =====" << endl;
    PrintArray(a3, "排序后");

    // 耗时统计
    auto start = chrono::high_resolution_clock::now();
    for (int i = 0; i < REPEAT; ++i) {
        vector<int> a = data;
        InsertSort(a);
    }
    auto end = chrono::high_resolution_clock::now();
    double insert_time = chrono::duration<double, micro>(end - start).count() / REPEAT;

    start = chrono::high_resolution_clock::now();
    for (int i = 0; i < REPEAT; ++i) {
        vector<int> a = data;
        MergeSort(a, 0, n - 1, temp);
    }
    end = chrono::high_resolution_clock::now();
    double merge_time = chrono::duration<double, micro>(end - start).count() / REPEAT;

    start = chrono::high_resolution_clock::now();
    for (int i = 0; i < REPEAT; ++i) {
        vector<int> a = data;
        QuickSort(a, 0, n - 1);
    }
    end = chrono::high_resolution_clock::now();
    double quick_time = chrono::duration<double, micro>(end - start).count() / REPEAT;

    cout << "\n===== 平均耗时 =====" << endl;
    cout << "插入排序(平均): " << insert_time << " us" << endl;
    cout << "归并排序(平均): " << merge_time << " us" << endl;
    cout << "快速排序(平均): " << quick_time << " us" << endl;
}

/* ================= 随机模式 ================= */
void RandomExperimentMode() {
    srand((unsigned)time(nullptr));

    ofstream fout("sort_result.csv");
    fout << "n,InsertSort(us),MergeSort(us),QuickSort(us)\n";

    vector<int> sizes = {1000, 2000, 5000, 10000, 20000, 50000};

    for (int n : sizes) {
        vector<int> data;
        GenerateData(data, n);
        vector<int> temp(n);

        auto t1 = chrono::high_resolution_clock::now();
        InsertSort(data);
        auto t2 = chrono::high_resolution_clock::now();
        double insert_time = chrono::duration<double, micro>(t2 - t1).count();

        GenerateData(data, n);
        t1 = chrono::high_resolution_clock::now();
        MergeSort(data, 0, n - 1, temp);
        t2 = chrono::high_resolution_clock::now();
        double merge_time = chrono::duration<double, micro>(t2 - t1).count();

        GenerateData(data, n);
        t1 = chrono::high_resolution_clock::now();
        QuickSort(data, 0, n - 1);
        t2 = chrono::high_resolution_clock::now();
        double quick_time = chrono::duration<double, micro>(t2 - t1).count();

        fout << n << "," << insert_time << "," << merge_time << "," << quick_time << "\n";
        cout << "n = " << n << " finished" << endl;
    }

    fout.close();
    cout << "\n随机实验完成，结果已保存到 sort_result.csv" << endl;
}

/* ================= 主函数 ================= */
int main() {
    cout << "========== 文件模式 ==========\n";
    FileMode();

    cout << "\n========== 随机模式 ==========\n";
    RandomExperimentMode();

    return 0;
}