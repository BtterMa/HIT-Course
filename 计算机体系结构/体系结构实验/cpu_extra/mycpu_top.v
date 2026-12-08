// 附加实验 EX1/EX2 共用的 LA32R 处理器。
//
// 本版的流水线结构：
//   取指 IF（extra_fetch） -> 译码执行 X -> 访存 M -> 写回 W
// 注意：译码和执行合并在 X 级，并没有单独的 ID/EX 级间寄存器。
// 流水线是否存在由级间寄存器及其更新条件决定，与拆成几个源文件无关。
//
// 级间保存的内容：
//   IF/X：x_valid、x_pc、x_inst；
//   X/M ：m_valid、运算结果、store 数据、目的寄存器及访存控制；
//   M/W ：w_valid、最终写回数据、目的寄存器及写使能。
// 三组寄存器在同一上升沿分别接收各自上游的旧值，不是串行执行的程序。
//
// 每个访存端口最多保留一个未完成事务；访存阻塞时，上游逐级保持。
// 所有数据访存按程序顺序发出，store 等待完成后才释放 M 级。
// 取指允许提前进行，但错误路径指令不能进入 M 级产生访存副作用。
module mycpu_top #(parameter ICACHE_ENABLE = 1)(
    // 公共时钟与低有效复位；内部状态在时钟上升沿采样复位。
    input wire clk, resetn,
    // 指令类 SRAM 端口：只读、每次读取一个 32 位指令字。
    output wire inst_sram_req, inst_sram_wr,
    output wire [1:0] inst_sram_size,
    output wire [3:0] inst_sram_wstrb,
    output wire [31:0] inst_sram_addr, inst_sram_wdata,
    input wire inst_sram_addr_ok, inst_sram_data_ok,
    input wire [31:0] inst_sram_rdata,
    // 数据类 SRAM 端口：支持读写、字/字节大小和逐字节写使能。
    output wire data_sram_req, data_sram_wr,
    output wire [1:0] data_sram_size,
    output wire [3:0] data_sram_wstrb,
    output wire [31:0] data_sram_addr, data_sram_wdata,
    input wire data_sram_addr_ok, data_sram_data_ok,
    input wire [31:0] data_sram_rdata,
    // 写回调试端口：提供提交到通用寄存器堆的 PC、目标和数值。
    output wire [31:0] debug_wb_pc,
    output wire [3:0] debug_wb_rf_we,
    output wire [4:0] debug_wb_rf_wnum,
    output wire [31:0] debug_wb_rf_wdata
);
    // ==================== 一、寄存器堆与流水级寄存器 ====================
    // 通用寄存器堆：组合读、时钟沿写。r0 在读端强制为零，写端屏蔽。
    // 其他寄存器不承诺复位值，测试程序需显式初始化后再使用。
    reg [31:0] rf[0:31];
    // valid=1 表示该级保存一条有效指令；valid=0 表示空泡。
    reg x_valid, m_valid, w_valid;
    // IF/X 寄存器：保存当前 X 级指令及其 PC，暂停时二者保持。
    reg [31:0] x_pc, x_inst;
    // X/M 寄存器：m_result 对普通指令是结果，对访存指令是有效地址。
    // m_store_data 保存经过前递的 store 源数据，不直接使用随后变化的 rf。
    reg [31:0] m_pc, m_result, m_store_data;
    reg [4:0] m_dest;
    // m_we：是否写寄存器；m_load/m_store：访问类型；m_byte：按字节访问。
    // m_sent：本条访存请求是否已经被 addr_ok 接收，防止重复发请求。
    reg m_we, m_load, m_store, m_byte, m_sent;
    // M/W 寄存器：保存最终写回结果；W 级无下游阻塞，每拍均能接收。
    reg [31:0] w_pc, w_result;
    reg [4:0] w_dest;
    reg w_we;

    // ==================== 二、X 级：字段拆分与指令译码 ====================
    // 三个寄存器字段在不同指令中作用不同，例如 store 的 rd 是源寄存器。
    wire [4:0] rd=x_inst[4:0], rj=x_inst[9:5], rk=x_inst[14:10];
    wire [11:0] i12=x_inst[21:10];
    // 算术/访存使用有符号 12 位立即数；逻辑立即数在运算时单独零扩展。
    wire [31:0] si12={{20{i12[11]}},i12};
    wire [31:0] upper={x_inst[24:5],12'b0};
    // 分支偏移以指令字为单位编码：先拼接低两位零，再符号扩展。
    // 26 位偏移由两段不相邻字段组成，不能直接取 x_inst[25:0]。
    wire [31:0] off16={{14{x_inst[25]}},x_inst[25:10],2'b0};
    wire [31:0] off26={{4{x_inst[9]}},x_inst[9:0],x_inst[25:10],2'b0};
    // 三寄存器算术/逻辑指令及乘法：通过高 17 位操作码区分。
    wire add_w=x_inst[31:15]==17'h20;
    wire sub_w=x_inst[31:15]==17'h22;
    wire and_w=x_inst[31:15]==17'h29;
    wire or_w =x_inst[31:15]==17'h2a;
    wire xor_w=x_inst[31:15]==17'h2b;
    wire mul_w=x_inst[31:15]==17'h38;
    // 立即数移位的移位量来自 rk 所在的 5 位字段，不读取 rf[rk]。
    wire slli=x_inst[31:15]==17'h81;
    wire srli=x_inst[31:15]==17'h89;
    // 立即数算术/逻辑、加载高位立即数和 PC 相对运算。
    wire addi=x_inst[31:22]==10'h00a;
    wire andi=x_inst[31:22]==10'h00d;
    wire ori =x_inst[31:22]==10'h00e;
    wire lu12i=x_inst[31:25]==7'h0a;
    wire pcaddu12i=x_inst[31:25]==7'h0e;
    // 访存译码：地址计算共用加法，字节/字差异保留到 M 级处理。
    wire ld_w=x_inst[31:22]==10'h0a2;
    wire ld_b=x_inst[31:22]==10'h0a0;
    wire st_w=x_inst[31:22]==10'h0a6;
    wire st_b=x_inst[31:22]==10'h0a4;
    // 分支和跳转：条件比较、目标地址计算均在 X 级完成，无延迟槽。
    wire jirl=x_inst[31:26]==6'h13;
    wire b=x_inst[31:26]==6'h14;
    wire bl=x_inst[31:26]==6'h15;
    wire beq=x_inst[31:26]==6'h16;
    wire bne=x_inst[31:26]==6'h17;
    // 额外保留早期课程实验中的 slti，不计入附加实验要求的 22 条。
    wire slti=x_inst[31:22]==10'h008;
    wire load=ld_w||ld_b, store=st_w||st_b;
    wire rr=add_w||sub_w||and_w||or_w||xor_w||mul_w;
    // 只有实际使用的源寄存器才参加相关性判断，避免对立即数字段误判。
    wire use_a=rr||slli||srli||addi||andi||ori||load||store||jirl||beq||bne||slti;
    wire use_b=rr||store||beq||bne;
    // store 和条件分支的第二源来自 rd；普通双操作数运算来自 rk。
    wire [4:0] src_b=(store||beq||bne)?rd:rk;
    // ==================== 三、M 级结果与流水线流动控制 ====================
    // 总线返回对齐的 32 位数据字。右移 0/8/16/24 位选择目标 byte，
    // 截取低 8 位后进行符号扩展，例如 8'h80 -> 32'hffffff80。
    wire [7:0] load_byte=data_sram_rdata >> {m_result[1:0],3'b0};
    wire [31:0] m_value=m_load ? (m_byte?{{24{load_byte[7]}},load_byte}:data_sram_rdata):m_result;
    // 地址握手不等于事务完成。m_ack 表示请求被收下，data_ok 才表示完成。
    wire m_ack=data_sram_req&&data_sram_addr_ok;
    // 非访存指令无需等待；访存指令需确认对应请求已接收并收到响应。
    // m_ack 也参与判断，从而支持地址接收和数据响应发生在同一拍。
    wire m_done=!(m_load||m_store) || (data_sram_data_ok&&(m_sent||m_ack));
    // M 级为空，或旧指令本拍能够离开时，才能接收新的 X 级指令。
    wire m_allow=!m_valid||m_done;
    // 显式标记 load-use 相关：载入结果未就绪时不能使用 m_value。
    // 本设计只有一个 M 槽位，因此 m_allow 也会阻塞所有后继指令；
    // hazard 是对相关条件的显式表达，不代表无关指令可绕过在途访存。
    wire hazard=m_valid&&m_load&&!m_done&&m_dest!=0&&
                ((use_a&&rj==m_dest)||(use_b&&src_b==m_dest));
    // fire 表示本拍真正转交指令；只有此时才允许产生分支重定向。
    wire x_fire=resetn&&x_valid&&m_allow&&!hazard;
    // X 级为空，或旧指令本拍能够转交 M 级时，IF 才能交付新指令。
    wire x_allow=!x_valid||x_fire;
    // ==================== 四、X 级：寄存器读取与数据前递 ====================
    // 前递优先级：零寄存器 > 更近的 M 级 > W 级 > 寄存器堆。
    // 比较、跳转基址和 store 数据也使用这些操作数，不能只对 ALU 前递。
    wire [31:0] a=rj==0?32'b0:
        (m_valid&&m_we&&m_dest==rj)?m_value:
        (w_valid&&w_we&&w_dest==rj)?w_result:rf[rj];
    wire [31:0] bv=src_b==0?32'b0:
        (m_valid&&m_we&&m_dest==src_b)?m_value:
        (w_valid&&w_we&&w_dest==src_b)?w_result:rf[src_b];
    // ==================== 五、X 级：组合运算及控制转移 ====================
    // 此组合块描述实际运算电路；无需另建 alu.v 才能构成 ALU。
    // 默认赋值避免锁存器。乘法只保留低 32 位，与 mul.w 语义一致。
    reg [31:0] result;
    always @* begin
        result=0;
        if (add_w) result=a+bv;
        else if (sub_w) result=a-bv;
        else if (and_w) result=a&bv;
        else if (or_w) result=a|bv;
        else if (xor_w) result=a^bv;
        else if (mul_w) result=a*bv;
        else if (slli) result=a<<rk;
        else if (srli) result=a>>rk;
        else if (addi||load||store) result=a+si12;
        else if (andi) result=a&{20'b0,i12};
        else if (ori) result=a|{20'b0,i12};
        else if (lu12i) result=upper;
        else if (pcaddu12i) result=x_pc+upper;
        // 链接值与跳转目标是两条不同的数据通路：写回 PC+4，取指去 target。
        else if (jirl||bl) result=x_pc+4;
        else if (slti) result={31'b0,($signed(a)<$signed(si12))};
    end
    // 仅列出的合法写寄存器指令允许写回；普通分支和 store 不写寄存器。
    wire reg_write=rr||slli||srli||addi||andi||ori||lu12i||pcaddu12i||load||jirl||bl||slti;
    wire taken=b||bl||jirl||(beq&&a==bv)||(bne&&a!=bv);
    // 暂停期间即使条件成立也不重复重定向，等指令真正流动时才跳转。
    wire redirect=x_fire&&taken;
    wire [31:0] target=jirl?a+off16:x_pc+((b||bl)?off26:off16);
    // ==================== 六、IF 级：取指模块连接 ====================
    // valid/ready 同时成立表示本拍可交付指令；redirect 的优先级更高，
    // 会禁止错误路径取指交付。store 地址送回取指模块用于缓存失效。
    wire f_valid;
    wire [31:0] f_pc,f_inst;
    extra_fetch #(.ICACHE_ENABLE(ICACHE_ENABLE)) fetch (
        .clk(clk),.resetn(resetn),.redirect(redirect),.target(target),
        .snoop_valid(m_valid&&m_store),.snoop_addr(m_result),
        .valid(f_valid),.ready(x_allow),.pc(f_pc),.instruction(f_inst),
        .req(inst_sram_req),.addr(inst_sram_addr),
        .addr_ok(inst_sram_addr_ok),.data_ok(inst_sram_data_ok),.rdata(inst_sram_rdata)
    );
    // ==================== 七、对外接口：类 SRAM 请求与写回跟踪 ====================
    // 指令端固定为只读、按字访问。
    assign inst_sram_wr=0;
    assign inst_sram_size=2'b10;
    assign inst_sram_wstrb=0;
    assign inst_sram_wdata=0;
    // M 级寄存器在等待期间保持，故地址、大小、写掩码和写数据随之保持。
    // 已经接收的请求由 m_sent 屏蔽，避免慢速内存或串口重复写入。
    assign data_sram_req=resetn&&m_valid&&(m_load||m_store)&&!m_sent;
    assign data_sram_wr=m_store;
    assign data_sram_size=m_byte?2'b00:2'b10;
    // 地址低两位为 00/01/10/11 时，字节写掩码为 0001/0010/0100/1000。
    assign data_sram_wstrb=m_store?(m_byte?(4'b0001<<m_result[1:0]):4'b1111):4'b0;
    assign data_sram_addr=m_result;
    // 将低字节复制到所有通道，仅由 wstrb 选中的通道真正写入。
    assign data_sram_wdata=m_byte?{4{m_store_data[7:0]}}:m_store_data;
    assign debug_wb_pc=w_pc;
    // 空泡、复位、r0 和不写寄存器的指令均不产生有效写回跟踪。
    assign debug_wb_rf_we={4{resetn&&w_valid&&w_we&&w_dest!=0}};
    assign debug_wb_rf_wnum=w_dest;
    assign debug_wb_rf_wdata=w_result;
    // ==================== 八、时序逻辑：流水级寄存器的实际更新 ====================
    // 非阻塞赋值在同一拍读取旧值，因此三组寄存器能够并行推进。
    // 没有进入相应更新分支的寄存器保持原值，这就是流水线暂停的实现。
    always @(posedge clk) begin
        if (!resetn) begin
            // 清除各级有效位和在途标志，禁止复位前的指令继续写回。
            x_valid<=0; m_valid<=0; w_valid<=0; m_sent<=0;
            x_pc<=0; x_inst<=0; m_pc<=0; m_result<=0; m_store_data<=0;
            m_dest<=0; m_we<=0; m_load<=0; m_store<=0; m_byte<=0;
            w_pc<=0; w_result<=0; w_dest<=0; w_we<=0;
        end else begin
            // W 级：提交上一拍已经进入 W 级的结果，禁止修改零寄存器。
            if (w_valid&&w_we&&w_dest!=0) rf[w_dest]<=w_result;
            // M/W：只有有效且完成的 M 指令才能进入 W，否则送入空泡。
            // W 无需因 M 等待而停住，避免一条旧指令重复提交。
            w_valid<=m_valid&&m_done;
            if (m_valid&&m_done) begin
                w_pc<=m_pc; w_result<=m_value; w_dest<=m_dest; w_we<=m_we;
            end
            // X/M：旧 M 指令完成后，可在同一拍接收新的 X 指令。
            // 若上游未交付（x_fire=0），清除 m_valid，形成空泡。
            if (m_allow) begin
                m_valid<=x_fire;
                m_sent<=0;
                if (x_fire) begin
                    m_pc<=x_pc; m_result<=result; m_store_data<=bv;
                    // bl 的目标寄存器固定为 r1；jirl 使用指令中的 rd。
                    m_dest<=bl?5'd1:rd; m_we<=reg_write;
                    m_load<=load; m_store<=store; m_byte<=ld_b||st_b;
                end
            // 已接收但尚未完成：记录已发送，并保持本条 M 指令的全部信息。
            end else if (m_ack) m_sent<=1;
            // IF/X：跳转优先，清空顺序路径；否则仅在 X 能接收时更新。
            // x_allow=0 时 x_pc/x_inst/x_valid 均保持，不丢弃被阻塞的指令。
            if (redirect) x_valid<=0;
            else if (x_allow) begin
                x_valid<=f_valid;
                if (f_valid) begin x_pc<=f_pc; x_inst<=f_inst; end
            end
        end
    end
endmodule
