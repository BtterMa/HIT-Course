// 取指流水级：类 SRAM 握手、返回缓冲、分支重定向和可选指令缓存。
// 每次最多保留一个未完成事务，通过状态机保存事务进度。
// 分支重定向后不直接遗忘旧事务：继续排空，用 killed 禁止旧响应交付。
// 本模块内部的四个状态是同一个取指级的事务状态，不是四个流水级。
module extra_fetch #(
    // 默认启用缓存；关闭后保留完全相同的取指握手行为。
    parameter ICACHE_ENABLE = 1,
    // 索引宽度为 8 时有 256 项，每项 4 字节，数据容量为 1 KiB。
    parameter INDEX_BITS = 8
)(
    input wire clk, resetn,
    input wire redirect,             // X 级有效跳转产生的重定向脉冲
    input wire [31:0] target,
    input wire snoop_valid,          // M 级当前存在 store，用于缓存失效
    input wire [31:0] snoop_addr,
    output wire valid,               // 当前有可交给 X 级的正确路径指令
    input wire ready,                // X 级本拍能够接收新指令
    output wire [31:0] pc, instruction,
    output wire req,
    output wire [31:0] addr,
    input wire addr_ok, data_ok,
    input wire [31:0] rdata
);
    // ==================== 一、状态和事务保存寄存器 ====================
    // IDLE     ：查缓存；命中时可直接交付，否则准备一个外部请求。
    // REQUEST  ：置 req，直到 addr_ok 接收；地址与 PC 使用锁存值。
    // WAIT_DATA：地址已经接收，撤销 req，等待 data_ok 返回。
    // HOLD     ：数据已经回来，但 X 级暂停，暂存指令等待交付。
    localparam IDLE=0, REQUEST=1, WAIT_DATA=2, HOLD=3;
    reg [1:0] state;
    // next_pc 是下一次准备取指的地址；request_pc 属于当前未完成事务。
    // 二者分开保存，才能在旧事务未结束时先记住跳转后的新目标。
    reg [31:0] next_pc, request_pc, held_data;
    reg killed;                     // 当前在途事务已属于错误路径
    // ==================== 二、直接映射指令缓存 ====================
    // 以默认 INDEX_BITS=8 为例：
    //   地址 [31:10] 是 tag，[9:2] 是索引，[1:0] 是字内偏移。
    // 指令按 4 字节对齐，每项保存完整指令，因此不需要多字块内选择。
    reg [(1<<INDEX_BITS)-1:0] cache_valid;
    reg [29-INDEX_BITS:0] tags [0:(1<<INDEX_BITS)-1];
    reg [31:0] words [0:(1<<INDEX_BITS)-1];
    wire [INDEX_BITS-1:0] index = next_pc[INDEX_BITS+1:2];
    wire [INDEX_BITS-1:0] fill_index = request_pc[INDEX_BITS+1:2];
    // 仅缓存 BaseRAM/ExtRAM 的 0x80000000～0x807fffff 地址范围。
    // 外设地址不缓存，避免将有副作用的读取当作普通存储器读取复用。
    wire cacheable = next_pc[31:23] == 9'h100;
    wire snoop_hit = snoop_valid && snoop_addr[31:2] == next_pc[31:2];
    // 命中必须同时满足：开关打开、地址可缓存、有效位和完整 tag 匹配。
    // 若正在写同一个字，本拍不能继续使用缓存中的旧指令。
    wire hit = ICACHE_ENABLE && cacheable && cache_valid[index] &&
               tags[index] == next_pc[31:INDEX_BITS+2] && !snoop_hit;
    // ==================== 三、握手和指令交付的组合逻辑 ====================
    // 地址被接收与数据返回分别判断，也允许二者发生在同一时钟周期。
    wire accepted = req && addr_ok;
    wire response = data_ok && (state == WAIT_DATA || accepted);
    wire response_valid = response && !killed;
    // WAIT_DATA 不再拉高 req，防止同一取指请求重复被从方接收。
    assign req = resetn && state == REQUEST;
    assign addr = request_pc;
    // 三种数据来源：缓存命中、当前总线响应、HOLD 中的保存数据。
    // redirect 优先屏蔽 valid，即使旧指令与跳转同拍返回也不会交付。
    assign valid = resetn && !redirect && ((state == IDLE && hit) ||
                   response_valid || state == HOLD);
    // PC 必须与指令使用同一事务的信息，不能用已被重定向的 next_pc
    // 去标注旧事务返回的指令，否则会造成指令与地址错配。
    assign pc = state == IDLE ? next_pc : request_pc;
    assign instruction = state == IDLE ? words[index] :
                         state == HOLD ? held_data : rdata;
    // ==================== 四、取指状态机与缓存回填 ====================
    always @(posedge clk) begin
        if (!resetn) begin
            state <= IDLE;
            next_pc <= 32'h80000000; // 平台要求复位后的首条指令地址
            request_pc <= 0;
            held_data <= 0;
            killed <= 0;
            cache_valid <= 0;       // 只清有效位，数据和 tag 无需逐项清零
        end else begin
            // 保守失效策略：store 对应的索引直接置无效，不再比较 tag。
            // 即使写的是同索引的其他地址，也只会多一次缺失，不会误命中。
            // 在 store 完成前每拍都失效，避免在途取指重新填入旧数据。
            if (snoop_valid)
                cache_valid[snoop_addr[INDEX_BITS+1:2]] <= 0;
            case (state)
                IDLE: begin
                    killed <= 0;
                    // IDLE 没有旧事务；有重定向时只更新目标，不发旧请求。
                    if (!redirect) begin
                        if (hit) begin
                            // 命中也必须等下游接收，不能在 ready=0 时跳过指令。
                            if (ready) next_pc <= next_pc + 4;
                        end else begin
                            // 缺失时锁存请求地址，下一拍进入 REQUEST 发请求。
                            request_pc <= next_pc;
                            state <= REQUEST;
                        end
                    end
                end
                // 未被接收时保持 REQUEST 和地址；接收后转为等待数据。
                REQUEST: if (accepted) state <= WAIT_DATA;
                // HOLD 的指令已保存在 held_data，直到 X 接收才退出。
                HOLD: if (ready) state <= IDLE;
                // WAIT_DATA 保持不动，统一由下面的 response 分支处理。
                default: begin end
            endcase
            // 响应处理优先于上面的普通状态转移，可覆盖同拍接收/返回情况。
            if (response) begin
                // 仅正确路径、可缓存且没有同索引 store 冲突的响应才回填。
                if (ICACHE_ENABLE && request_pc[31:23] == 9'h100 &&
                    !killed && !redirect &&
                    !(snoop_valid && snoop_addr[INDEX_BITS+1:2] == fill_index)) begin
                    cache_valid[fill_index] <= 1;
                    tags[fill_index] <= request_pc[31:INDEX_BITS+2];
                    words[fill_index] <= rdata;
                end
                // killed 是先前跳转留下的标记，redirect 是本拍刚发生的跳转。
                // 两者都意味着旧响应必须丢弃；next_pc 保留新的跳转目标。
                if (killed || redirect) begin
                    state <= IDLE;
                    killed <= 0;
                end else begin
                    next_pc <= request_pc + 4;
                    // 下游就绪时本拍直接交付；否则保存数据并进入 HOLD。
                    // data_ok 不支持反压，不能要求存储器一直保持返回数据。
                    held_data <= rdata;
                    state <= ready ? IDLE : HOLD;
                end
            end
            // ==================== 五、分支重定向（最高更新优先级） ====================
            // 此块放在最后，同一寄存器的非阻塞赋值以最后一次为准。
            // 因而“旧响应返回”和“新跳转”同拍时，跳转目标不会被 PC+4 覆盖。
            if (redirect) begin
                next_pc <= target;
                if (state == REQUEST || state == WAIT_DATA) begin
                    // 旧事务尚未结束：保留事务状态，标记它后续返回时作废。
                    // 即使旧地址尚未接收，本实现也采用完成后丢弃的统一策略。
                    if (!response) killed <= 1;
                end else begin
                    // IDLE/HOLD 没有未完成事务，可立即丢掉旧缓冲并回到查找。
                    state <= IDLE;
                    killed <= 0;
                end
            end
        end
    end
endmodule
