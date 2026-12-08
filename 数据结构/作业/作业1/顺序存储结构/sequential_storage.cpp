#include <iostream>
using namespace std;

#define max 100

// 线性表的顺序存储
typedef int Elemtype, position;
struct LIST {
  Elemtype elements[max];
  position last;
};

LIST L, L1, L2;

// 删除
void Delete(position p, LIST &L) {
  if (p > L.last || p < 1) {
    cout << "Error: Position is out of range." << endl;
  } else {
    for (position q = p; q < L.last; q++) {
      L.elements[q] = L.elements[q + 1];
    }
    L.last--;
  }
}

// 去重
void DeleteSameElem(LIST &L) {
  if (L.last >= 1) {
    position p = 1;
    for (position q = 2; q <= L.last; q++) {
      if (L.elements[q] != L.elements[p]) {
        p++;
        L.elements[p] = L.elements[q];
      }
    }
    L.last = p;
    for (position i = 1; i <= L.last; i++) {
      cout << L.elements[i] << " ";
    }
    cout << endl;
  }
}

// 调换
void Reverse(LIST &L, position p, position q) {
  if (q > 1) {
    while (p < q) {
      Elemtype tmp = L.elements[p];
      L.elements[p] = L.elements[q];
      L.elements[q] = tmp;
      p++;
      q--;
    }
  }
}

// 循环
void Rotate(int n, position k, LIST &L) {
  k %= L.last;
  if (k == 0)
    return;

  if (n == 1) { // L
    Reverse(L, 1, k);
    Reverse(L, k + 1, L.last);
    Reverse(L, 1, L.last);
  }
  if (n == 2) { // R
    Reverse(L, L.last + 1 - k, L.last);
    Reverse(L, 1, L.last - k);
    Reverse(L, 1, L.last);
  }
}

// 合并
LIST Combine(LIST L1, LIST L2) {
  position p = 1, q = 1, r = 1;
  L.last = L1.last + L2.last;
  while (p <= L1.last && q <= L2.last) {
    if (L1.elements[p] < L2.elements[q]) {
      L.elements[r] = L1.elements[p];
      p++;
    } else {
      L.elements[r] = L2.elements[q];
      q++;
    }
    r++;
  }
  while (p <= L1.last) {
    L.elements[r] = L1.elements[p];
    p++;
    r++;
  }
  while (q <= L2.last) {
    L.elements[r] = L2.elements[q];
    q++;
    r++;
  }
  return L;
}

int main(int argc, char **argv) {
  int n;
  cout << "Select Operation:" << endl;
  cout << "1. Delete element at position" << endl;
  cout << "2. Remove duplicates from sorted list" << endl;
  cout << "3. Reverse list" << endl;
  cout << "4. Left/Right cyclic shift" << endl;
  cout << "5. Merge two sorted lists" << endl;
  cout << "Choice: ";
  cin >> n;

  switch (n) {
  case 1:
    position p;
    cout << "Enter list length: ";
    cin >> L.last;
    cout << "Enter elements: " << endl;
    for (int i = 1; i <= L.last; i++)
      cin >> L.elements[i];
    cout << "Enter position to delete: ";
    cin >> p;
    Delete(p, L);
    cout << "Result: ";
    for (int i = 1; i <= L.last; i++)
      cout << L.elements[i] << " ";
    break;

  case 2:
    cout << "Enter list length: ";
    cin >> L.last;
    cout << "Enter sorted elements: " << endl;
    for (int i = 1; i <= L.last; i++)
      cin >> L.elements[i];
    cout << "Result: ";
    DeleteSameElem(L);
    break;

  case 3:
    cout << "Enter list length: ";
    cin >> L.last;
    cout << "Enter elements: " << endl;
    for (int i = 1; i <= L.last; i++)
      cin >> L.elements[i];
    Reverse(L, 1, L.last);
    cout << "Result: ";
    for (int i = 1; i <= L.last; i++)
      cout << L.elements[i] << " ";
    break;

  case 4:
    cout << "Enter list length: ";
    cin >> L.last;
    cout << "Enter elements: " << endl;
    for (int i = 1; i <= L.last; i++)
      cin >> L.elements[i];
    int direction;
    position k;
    cout << "Direction (1.Left, 2.Right): ";
    cin >> direction;
    cout << "Distance: ";
    cin >> k;
    Rotate(direction, k, L);
    cout << "Result: ";
    for (int i = 1; i <= L.last; i++)
      cout << L.elements[i] << " ";
    break;

  case 5:
    cout << "List 1 length: ";
    cin >> L1.last;
    cout << "List 1 sorted elements: " << endl;
    for (int i = 1; i <= L1.last; i++)
      cin >> L1.elements[i];
    cout << "List 2 length: ";
    cin >> L2.last;
    cout << "List 2 sorted elements: " << endl;
    for (int i = 1; i <= L2.last; i++)
      cin >> L2.elements[i];
    L = Combine(L1, L2);
    cout << "Merged result: ";
    for (int i = 1; i <= L.last; i++)
      cout << L.elements[i] << " ";
    break;
  }
  cout << endl;
  return 0;
}