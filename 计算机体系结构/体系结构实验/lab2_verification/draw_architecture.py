"""Draw the actual lab2 CPU architecture as matching PNG and editable SVG."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import html
import math

W,H=3360,1810
OUT=Path(__file__).resolve().parent.parent/'cpu_lab2'/'figures'
OUT.mkdir(exist_ok=True)
im=Image.new('RGB',(W,H),'white')
d=ImageDraw.Draw(im)
svg=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">',
     '<rect width="100%" height="100%" fill="white"/>']
BLUE='#315b9b'; RED='#c53742'; GREEN='#358344'; ORANGE='#d66b18'; PURPLE='#7936ad'; TEAL='#008a93'; GRAY='#667085'; INK='#192534'
fontdir=Path('C:/Windows/Fonts')
fonts={}
def font(size,bold=False):
    key=(size,bold)
    if key not in fonts:
        fonts[key]=ImageFont.truetype(str(fontdir/('msyhbd.ttc' if bold else 'msyh.ttc')),size)
    return fonts[key]

def text(x,y,s,size=24,color=INK,bold=False,anchor='start'):
    d.text((x,y),s,font=font(size,bold),fill=color,anchor={'start':'ls','middle':'ms','end':'rs'}[anchor])
    svg.append(f'<text x="{x}" y="{y}" fill="{color}" font-family="Microsoft YaHei, Noto Sans CJK SC, sans-serif" font-size="{size}" font-weight="{700 if bold else 400}" text-anchor="{anchor}">{html.escape(s)}</text>')

def caption(x,y,s,size,color,anchor='start'):
    bbox=d.textbbox((x,y),s,font=font(size),anchor={'start':'ls','middle':'ms','end':'rs'}[anchor])
    l,t,r,b=bbox
    d.rectangle((l-4,t-3,r+4,b+3),fill='white')
    svg.append(f'<rect x="{l-4}" y="{t-3}" width="{r-l+8}" height="{b-t+6}" fill="white"/>')
    text(x,y,s,size,color,anchor=anchor)

def box(x,y,w,h,fill='#f7f9fc',stroke='#cbd2dc',radius=16,width=3):
    d.rounded_rectangle((x,y,x+w,y+h),radius,fill,stroke,width)
    svg.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{radius}" fill="{fill}" stroke="{stroke}" stroke-width="{width}"/>')

def line(points,color,width=4,arrow=True,halo=True):
    pts=[(float(x),float(y)) for x,y in points]
    if halo:
        d.line(pts,fill='white',width=width+6,joint='curve')
        svg.append(f'<polyline points="{" ".join(f"{x},{y}" for x,y in pts)}" fill="none" stroke="white" stroke-width="{width+6}"/>')
    d.line(pts,fill=color,width=width,joint='curve')
    svg.append(f'<polyline points="{" ".join(f"{x},{y}" for x,y in pts)}" fill="none" stroke="{color}" stroke-width="{width}" stroke-linejoin="round"/>')
    if arrow:
        (x0,y0),(x,y)=pts[-2:]
        a=math.atan2(y-y0,x-x0); r=15
        poly=[(x,y),(x-r*math.cos(a)+6*math.sin(a),y-r*math.sin(a)-6*math.cos(a)),
                    (x-r*math.cos(a)-6*math.sin(a),y-r*math.sin(a)+6*math.cos(a))]
        d.polygon(poly,fill=color)
        svg.append(f'<polygon points="{" ".join(f"{px},{py}" for px,py in poly)}" fill="{color}"/>')

def dot(x,y,color):
    d.ellipse((x-5,y-5,x+5,y+5),fill=color)
    svg.append(f'<circle cx="{x}" cy="{y}" r="5" fill="{color}"/>')

text(80,78,'五段流水线 CPU ＋ 动态分支预测：整体结构框图',48,bold=True)
text(82,123,'对应 cpu_lab2 实际实现｜方括号表示总线位宽｜青色为新增或重点修改的预测逻辑',25,GRAY)
box(80,151,600,56,'#e8f6f6',TEAL,12,2); text(105,189,'64 项 BTB ＋ 每项两位饱和计数器',25,TEAL,True)
box(710,151,520,56,'#f1f5fd',BLUE,12,2); text(735,189,'IF 提前预测，ID 核对与恢复',25,BLUE,True)
box(1260,151,650,56,'#faf5ff',PURPLE,12,2); text(1285,189,'预测器属于 IF 内部，不增加流水段',25,PURPLE,True)

# Draw module enclosures before connecting ports.
box(80,360,600,420,'#edf3fc',BLUE)
box(840,360,440,300,'#fff8e5','#b89019')
box(1450,360,350,300,'#edf5e9','#608c43')
box(1970,360,350,300,'#edf5e9','#608c43')
box(2490,360,350,300,'#edf3fc',BLUE)
box(3000,360,280,300,'#f6f6f6','#737373')

text(320,402,'IF 取指段 · if_stage',32,INK,True,'middle')
box(110,485,245,200,'#dff5f2',TEAL,12)
text(232,524,'BTB ＋ 两位计数器',25,TEAL,True,'middle')
text(232,559,'lab2_btb_predictor',20,TEAL,False,'middle')
text(232,600,'64 项：valid / tag',22,INK,False,'middle')
text(232,633,'target / counter',22,INK,False,'middle')
text(232,665,'unconditional',22,INK,False,'middle')
box(400,485,240,170,'#dff5f2',TEAL,12)
text(520,527,'下一条 PC 选择',27,TEAL,True,'middle')
text(520,565,'纠错地址优先',25,INK,True,'middle')
text(520,605,'否则采用预测地址',22,INK,False,'middle')
text(520,638,'nextpc',23,TEAL,False,'middle')
box(110,710,245,48,'white',BLUE,8,2)
text(232,744,'if_pc / if_valid',22,BLUE,False,'middle')

for cx,title,subtitle in [(1060,'ID 译码段','id_stage'),(1625,'EXE 执行段','exe_stage'),
                          (2145,'MEM 访存段','mem_stage'),(2665,'WB 写回段','wb_stage')]:
    text(cx,403,title,33,INK,True,'middle'); text(cx,438,subtitle,24,GRAY,False,'middle')
text(1060,496,'译码 / regfile / 数据前递',25,INK,False,'middle')
text(1060,538,'实际分支判断 ＋ 预测核对',26,TEAL,True,'middle')
text(1060,578,'id_fire 有效时纠错、训练',24,TEAL,False,'middle')
text(1060,621,'错误时取消下一拍 ID 有效位',23,INK,False,'middle')
text(1625,503,'ALU（含 mul.w）',26,INK,False,'middle')
text(1625,546,'发出数据访存请求',25,INK,False,'middle')
text(1625,598,'基本数据通路保留',23,GRAY,False,'middle')
text(2145,503,'接收 load 数据',26,INK,False,'middle')
text(2145,546,'选择最终结果',25,INK,False,'middle')
text(2145,598,'基本数据通路保留',23,GRAY,False,'middle')
text(2665,503,'寄存器写回',26,INK,False,'middle')
text(2665,546,'输出 debug 信息',25,INK,False,'middle')
text(2665,598,'有效位保护写回',23,GRAY,False,'middle')
text(3140,402,'自动测试 debug',26,INK,True,'middle')
for y,s in zip([460,505,550,595],['debug_wb_pc [32]','debug_wb_rf_wen','debug_wb_rf_wnum [5]','debug_wb_rf_wdata [32]']):
    text(3020,y,s,20)

# Memory blocks.
box(80,900,600,165,'#fff0e4',ORANGE)
text(380,951,'指令存储器 inst_ram',31,INK,True,'middle')
text(380,993,'同步读：本拍给地址，下一拍返回指令',23,INK,False,'middle')
text(380,1032,'返回数据与 if_pc 对应',22,GRAY,False,'middle')
box(1470,900,650,165,'#fff0e4',ORANGE)
text(1795,951,'数据存储器 data_ram',31,INK,True,'middle')
text(1795,993,'同步读 / 写；EXE 请求，MEM 接收',24,INK,False,'middle')
text(1795,1032,'接口和基本访存路径保持不变',22,GRAY,False,'middle')

# Public clock/reset annotation, not a physical timing/frequency claim.
line([(80,316),(3280,316)],'#b3bac4',2,False,False)
text(1710,297,'公共控制：clk ＋ resetn（外部低有效，顶层转换为内部高有效 reset）',25,GRAY,False,'middle')

# Interstage forward/valid and reverse ready paths.
stages=[(680,840,'if_to_id_bus [96]',True),(1280,1450,'id_to_exe_bus [155]',False),
        (1800,1970,'exe_to_mem_bus [71]',False),(2320,2490,'mem_to_wb_bus [70]',False)]
for x1,x2,label,new in stages:
    line([(x1,465),(x2,465)],BLUE,5)
    text((x1+x2)/2,432,label,21,TEAL if new else BLUE,new,'middle')
    text((x1+x2)/2,504,'＋ valid',22,BLUE,False,'middle')
for x1,x2,label in [(840,680,'id_allow_in'),(1450,1280,'exe_allow_in'),
                    (1970,1800,'mem_allow_in'),(2490,2320,'wb_allow_in')]:
    line([(x1,625),(x2,625)],RED,4)
line([(2840,465),(3000,465)],GRAY,4)

# ID feedback: 100 = recovery 33 + training 67. Its unpacking is inside IF.
line([(1060,360),(1060,252),(520,252),(520,435)],PURPLE,5)
text(1078,244,'id_to_if_bus [100] ＝ 纠错 33 位 ＋ 训练 67 位',26,PURPLE,True)
dot(520,435,PURPLE)
line([(520,435),(232,435),(232,485)],PURPLE,4)
text(245,468,'训练 [67]',23,PURPLE)
line([(520,435),(520,485)],PURPLE,4)
text(545,467,'纠错 [33]',22,PURPLE)

# IF internal query, prediction output, and next-PC state update.
line([(232,710),(232,685)],GRAY,3)
text(120,704,'查询 if_pc',19,GRAY)
line([(355,577),(400,577)],TEAL,4)
text(377,705,'predicted_next_pc [32]',20,TEAL,False,'middle')
line([(465,655),(465,735),(355,735)],TEAL,3)
text(477,766,'nextpc → PC 寄存器',20,TEAL)

# SRAM request/response paths.
line([(600,655),(600,900)],ORANGE,4)
text(611,831,'inst_sram_en',21,ORANGE)
text(611,862,'inst_sram_addr [32]',21,ORANGE)
line([(165,900),(165,780)],ORANGE,4)
text(84,865,'inst_sram_rdata [32]',22,ORANGE)
line([(1510,660),(1510,900)],ORANGE,4)
text(1525,768,'data_sram_en / wen [4]',23,ORANGE)
text(1525,807,'data_sram_addr [32]',23,ORANGE)
text(1525,846,'data_sram_wdata [32]',23,ORANGE)
line([(2120,990),(2260,990),(2260,660)],ORANGE,4)
text(2278,853,'data_sram_rdata [32]',23,ORANGE)

# Forwarding/return paths; crossovers without dots are not connections.
line([(1450,575),(1385,575),(1385,1155),(925,1155),(925,660)],GREEN,4)
line([(2320,575),(2390,575),(2390,1240),(1060,1240),(1060,660)],GREEN,4)
line([(2665,660),(2665,1325),(1185,1325),(1185,660)],GREEN,4)
caption(945,1125,'exe_to_id_bypass_bus [38] ＋ exe_valid / exe_is_load',24,GREEN)
caption(1430,1210,'mem_to_id_bypass_bus [38] ＋ mem_valid',25,GREEN)
caption(1840,1295,'wb_to_id_bus [38] ＋ wb_valid',25,GREEN)
for cx,label in [(760,'id_allow_in'),(1365,'exe_allow_in'),(1885,'mem_allow_in'),(2405,'wb_allow_in')]:
    caption(cx,697,label,23,RED,'middle')

# Bottom cards give the exact pack layouts without cluttering stage arrows.
box(80,1410,1000,295,'#f6fbfd','#cbdde5',14,2)
text(105,1454,'变化一：IF → ID 从 64 位扩展为 96 位',29,TEAL,True)
text(105,1502,'{ if_pc [32], inst [32], predicted_next_pc [32] }',25,BLUE)
text(105,1550,'预测值与指令一起锁存，暂停时仍保持对应。',25)
text(105,1596,'ID 实际判断后比较：预测下一条 PC ≟ 实际下一条 PC',24)
text(105,1642,'一致：继续执行；不一致：反馈正确地址并取消错误指令。',24)

box(1120,1410,1120,295,'#faf7ff','#ddcde9',14,2)
text(1145,1454,'变化二：ID → IF 从 34 位扩展为 100 位',29,PURPLE,True)
text(1145,1502,'纠错 [33]：{ br_taken_cancel [1], actual_next_pc [32] }',24,PURPLE)
text(1145,1548,'训练 [67]：{ id_fire && is_branch [1], id_pc [32],',24,PURPLE)
text(1285,1587,'br_target [32], br_taken [1], is_unconditional [1] }',24,PURPLE)
text(1145,1642,'仅有效分支实际推进时训练；BTB 始终保存真正的跳转目标。',24)

box(2280,1410,1000,295,'#fafbfc','#d5d9df',14,2)
text(2305,1454,'连线图例',29,INK,True)
for y,color,label in [(1500,BLUE,'级间前向数据 ＋ valid'),(1541,RED,'反向 allow_in 握手'),
                       (1582,GREEN,'前递 / 寄存器写回'),(1623,ORANGE,'同步 SRAM 接口'),
                       (1664,PURPLE,'ID 纠错与预测器训练反馈')]:
    line([(2305,y-8),(2360,y-8)],color,5,False,False); text(2380,y,label,23,color)

text(80,1755,'注：方括号为位宽，不是 Verilog 下标；交叉线无圆点不连接。debug 输出来自 WB，有效写回由写使能指示。',23,GRAY)
text(80,1790,'时空图观察信号：IF d_if_pc；ID d_id_pc；EXE d_exe_pc；MEM d_mem_pc；WB d_wb_pc（无效时显示 Z）。',23,GRAY)
svg.append('</svg>')
png=OUT/'实验二_五段流水线与分支预测_整体结构.png'
vector=png.with_suffix('.svg')
im.save(png)
vector.write_text('\n'.join(svg),encoding='utf-8')
print(png)
print(vector)
