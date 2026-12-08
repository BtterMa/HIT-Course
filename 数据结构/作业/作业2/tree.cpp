#include <iostream>
using namespace std;

#define MAXSIZE 1000
typedef char DataType;

typedef struct BTNode {
    DataType data;
    struct BTNode *lchild;
    struct BTNode *rchild;
} BTNode, *BTREE;

typedef struct {
    BTREE elem[MAXSIZE];
    int top;
} Stack;

typedef struct {
    BTREE elem[MAXSIZE];
    int front, rear;
} Queue;

void InitStack(Stack &S) {
    S.top = -1;
}

bool StackEmpty(Stack S) {
    return S.top == -1;
}

void Push(Stack &S, BTREE x) {
    if (S.top < MAXSIZE - 1)
        S.elem[++S.top] = x;
}

void Pop(Stack &S, BTREE &x) {
    if (!StackEmpty(S))
        x = S.elem[S.top--];
}

void GetTop(Stack S, BTREE &x) {
    if (!StackEmpty(S))
        x = S.elem[S.top];
}

void InitQueue(Queue &Q) {
    Q.front = Q.rear = 0;
}

bool QueueEmpty(Queue Q) {
    return Q.front == Q.rear;
}

void EnQueue(Queue &Q, BTREE x) {
    if ((Q.rear + 1) % MAXSIZE != Q.front) {
        Q.elem[Q.rear] = x;
        Q.rear = (Q.rear + 1) % MAXSIZE;
    }
}

void DeQueue(Queue &Q, BTREE &x) {
    if (!QueueEmpty(Q)) {
        x = Q.elem[Q.front];
        Q.front = (Q.front + 1) % MAXSIZE;
    }
}

void CreateBTree(BTREE &T) {
    DataType ch;
    cin >> ch;
    if (ch == '#') {
        T = NULL;
    } else {
        T = new BTNode;
        T->data = ch;
        CreateBTree(T->lchild);
        CreateBTree(T->rchild);
    }
}


void PrintBTree(BTREE T) {
    if (T == NULL) {
        cout << "#";
        return;
    }
    cout << T->data;
    cout << "(";
    PrintBTree(T->lchild);
    cout << ",";
    PrintBTree(T->rchild);
    cout << ")";
}

//访问结点

void Visit(BTREE T) {
    if (T) cout << T->data << " ";
}


 // 递归遍历
void PreOrderRec(BTREE T) {
    if (T) {
        Visit(T);
        PreOrderRec(T->lchild);
        PreOrderRec(T->rchild);
    }
}

void InOrderRec(BTREE T) {
    if (T) {
        InOrderRec(T->lchild);
        Visit(T);
        InOrderRec(T->rchild);
    }
}

void PostOrderRec(BTREE T) {
    if (T) {
        PostOrderRec(T->lchild);
        PostOrderRec(T->rchild);
        Visit(T);
    }
}

//非递归先序遍历

void PreOrder(BTREE T) {
    Stack S;
    InitStack(S);
    BTREE p = T;

    while (p || !StackEmpty(S)) {
        if (p) {
            Visit(p);
            Push(S, p);
            p = p->lchild;
        } else {
            Pop(S, p);
            p = p->rchild;
        }
    }
}


//  非递归中序遍历

void InOrder(BTREE T) {
    Stack S;
    InitStack(S);
    BTREE p = T;

    while (p || !StackEmpty(S)) {
        if (p) {
            Push(S, p);
            p = p->lchild;
        } else {
            Pop(S, p);
            Visit(p);
            p = p->rchild;
        }
    }
}


 // 非递归后序遍历
void PostOrder(BTREE T) {
    Stack S;
    InitStack(S);
    BTREE p = T, last = NULL;

    while (p || !StackEmpty(S)) {
        if (p) {
            Push(S, p);
            p = p->lchild;
        } else {
            GetTop(S, p);
            if (p->rchild && p->rchild != last) {
                p = p->rchild;
            } else {
                Pop(S, p);
                Visit(p);
                last = p;
                p = NULL;
            }
        }
    }
}


//层序遍历

void LevelOrder(BTREE T) {
    if (!T) return;
    Queue Q;
    InitQueue(Q);
    EnQueue(Q, T);

    while (!QueueEmpty(Q)) {
        BTREE p;
        DeQueue(Q, p);
        Visit(p);
        if (p->lchild) EnQueue(Q, p->lchild);
        if (p->rchild) EnQueue(Q, p->rchild);
    }
}

/*======================
  主函数
======================*/
int main() {
    BTREE T;

    cout << "请输入二叉树（先序，# 表示空结点）：" << endl;
    CreateBTree(T);

    cout << "\n二叉树的广义表表示：" << endl;
    PrintBTree(T);
    cout << endl;

    cout << "\n先序遍历（递归）：" << endl;
    PreOrderRec(T);

    cout << "\n先序遍历（非递归）：" << endl;
    PreOrder(T);

    cout << "\n\n中序遍历（递归）：" << endl;
    InOrderRec(T);

    cout << "\n中序遍历（非递归）：" << endl;
    InOrder(T);

    cout << "\n\n后序遍历（递归）：" << endl;
    PostOrderRec(T);

    cout << "\n后序遍历（非递归）：" << endl;
    PostOrder(T);

    cout << "\n\n层序遍历：" << endl;
    LevelOrder(T);
    cout << endl;

    return 0;
}