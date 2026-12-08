import pandas as pd
import matplotlib.pyplot as plt

# 读取 CSV 文件
df = pd.read_csv(".\output\sort_result.csv")


n = df["n"]
insert_time = df["InsertSort(us)"]
merge_time = df["MergeSort(us)"]
quick_time = df["QuickSort(us)"]

# 画图
plt.figure(figsize=(8, 6))

plt.plot(n, insert_time, marker='o', label='Insert Sort')
plt.plot(n, merge_time, marker='s', label='Merge Sort')
plt.plot(n, quick_time, marker='^', label='Quick Sort')

# 图像设置
plt.xlabel("Data Size (n)")
plt.ylabel("Time (microseconds)")
plt.title("Sorting Algorithm Performance Comparison")
plt.legend()
plt.grid(True)

# 显示图像
plt.tight_layout()
plt.show()