#include <iostream>
#include <cstdlib>
using namespace std;
//中文编码总有问题，决定采用英文。
typedef int Elemtype;

struct ListNode {
    Elemtype data;
    ListNode *next;
};

typedef ListNode *LIST;
typedef ListNode *Position;

// 尾插
void Insert(LIST &L, Elemtype x) {
    Position p = L;
    while (p->next != NULL) p = p->next;
    Position newNode = new ListNode;
    newNode->data = x;
    newNode->next = NULL;
    p->next = newNode;
}

// 输出
void Output(LIST &L) {
    Position p = L->next;
    if (!p) { cout << "The list is empty.\n"; return; }
    while (p) { cout << p->data << " "; p = p->next; }
    cout << endl;
}

// 删除
void Delete(int x, LIST &L) {
    Position p = L;
    for (int i=1; i<x && p&&p->next; i++) p = p->next;
    if (!p || !p->next) return;
    Position q = p->next;
    p->next = q->next;
    delete q;
}

// 去重
void DeleteSameElem(LIST &L) {
    Position p = L->next;
    while (p&&p->next) {
        if (p->data == p->next->data) {
            Position q = p->next;
            p->next = q->next;
            delete q;
        } else p = p->next;
    }
}

// 逆置
void Reverse(LIST &L) {
    Position p = L->next;
    L->next = NULL;
    while (p) {
        Position q = p->next;
        p->next = L->next;
        L->next = p;
        p = q;
    }
}

// 循环移动
void Rotate(LIST &L, int k, int way) {
    int len = 0;
    Position p = L->next, tail;
    if (!p) return;
    while (p) { len++; tail = p; p = p->next; }
    k %= len;
    if (k == 0) return; // No rotation needed
    if (way == 2) k = len - k; // Convert right rotate to left rotate logic
    
    p = L->next;
    for (int i=1; i<k; i++) p = p->next;
    
    tail->next = L->next;
    L->next = p->next;
    p->next = NULL;
}

// 合并
void Combine(LIST &L1, LIST &L2, LIST &L) {
    Position p = L1->next, q = L2->next, r = L;
    while (p && q) {
        if (p->data < q->data) { r->next = p; p = p->next; }
        else { r->next = q; q = q->next; }
        r = r->next;
    }
    r->next = p ? p : q;
}

int main() {
    LIST L = new ListNode;
    LIST L1 = new ListNode;
    LIST L2 = new ListNode;
    L->next = L1->next = L2->next = NULL;

    Elemtype elem;
    int op;

    cout << "1: Delete element at position\n"
         << "2: Remove duplicate elements\n"
         << "3: Reverse list\n"
         << "4: Rotate Left/Right by k\n"
         << "5: Merge two sorted lists\n"
         << "Select an option: ";
    cin >> op;

    switch(op){
        case 1:
            cout << "Enter elements (Enter -1 to end):\n";
            while(cin >> elem && elem != -1) Insert(L, elem);
            cout << "Enter position to delete: ";
            int pos; cin >> pos;
            Delete(pos, L);
            cout << "Result: ";
            Output(L);
            break;

        case 2:
            cout << "Enter elements (Enter -1 to end):\n";
            while(cin >> elem && elem != -1) Insert(L, elem);
            DeleteSameElem(L);
            cout << "Result: ";
            Output(L);
            break;

        case 3:
            cout << "Enter elements (Enter -1 to end):\n";
            while(cin >> elem && elem != -1) Insert(L, elem);
            Reverse(L);
            cout << "Result: ";
            Output(L);
            break;

        case 4:
            cout << "Enter elements (Enter -1 to end):\n";
            while(cin >> elem && elem != -1) Insert(L, elem);
            int way, k;
            cout << "1: Left Rotate, 2: Right Rotate: "; cin >> way;
            cout << "Number of positions: "; cin >> k;
            Rotate(L, k, way);
            cout << "Result: ";
            Output(L);
            break;

        case 5:
            cout << "List 1 (Enter -1 to end):\n";
            while(cin >> elem && elem != -1) Insert(L1, elem);
            cout << "List 2 (Enter -1 to end):\n";
            while(cin >> elem && elem != -1) Insert(L2, elem);
            Combine(L1, L2, L);
            cout << "Merged Result: ";
            Output(L);
            break;
    }

    cout << "\nPress Enter to exit...";
    cin.ignore();
    cin.get();
    return 0;
}