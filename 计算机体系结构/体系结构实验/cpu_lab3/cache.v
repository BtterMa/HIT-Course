`timescale 1ns / 1ps
//顶层接口、命中判断、状态机、LRU 和回填控制
module cache (
    input wire clk,
    input wire resetn,

    input wire cpu_req,
    input wire [31:0] cpu_addr,
    output wire [31:0] cache_rdata,
    output wire cache_addr_ok,
    output wire cache_data_ok,

    output wire [3:0] arid,
    output wire [31:0] araddr,
    output wire arvalid,
    input wire arready,
    input wire [3:0] rid,

    input wire [31:0] rdata,
    input wire rlast,
    input wire rvalid,
    output wire rready
);
    //定义四个状态
    localparam IDLE = 2'd0, LOOKUP = 2'd1,
               MISS = 2'd2, REFILL = 2'd3;
    reg [1:0] state;
    reg [31:0] req_addr;//已经被Cache接受的请求地址
    reg victim;
    reg [2:0] refill_count;

    reg [127:0] lru;
    reg [127:0] valid0, valid1;//有效，单独寄存器保存
    reg rd_valid0, rd_valid1;
    wire [19:0] rd_tag0, rd_tag1;
    wire [255:0] rd_line0, rd_line1;
    wire [6:0] req_index = req_addr[11:5];//Index

    //判断命中
    wire hit0 = rd_valid0 && (rd_tag0 == req_addr[31:12]);//TAG
    wire hit1 = rd_valid1 && (rd_tag1 == req_addr[31:12]);
    wire hit = hit0 || hit1;
    wire accept = cpu_req && cache_addr_ok;//CPU 地址握手条件成立
    wire refill_fire = rvalid && rready;//AXI握手条件成立
    wire refill_done = refill_fire && rlast;
    
    wire [2:0] refill_bank = req_addr[4:2] + refill_count;
    wire [31:0] hit_data = hit0 ?//从命中的路中选择需要的字
        rd_line0[req_addr[4:2]*32 +: 32] :
        rd_line1[req_addr[4:2]*32 +: 32];

    //产生有效信号并输出数据
    assign cache_addr_ok = resetn &&
        ((state == IDLE) || ((state == LOOKUP) && hit));
    assign cache_data_ok = resetn &&
        (((state == LOOKUP) && hit) ||
         (refill_fire && (refill_count == 3'd0)));
    assign cache_rdata = !cache_data_ok ? 32'b0 :
                        (state == LOOKUP) ? hit_data : rdata;
    assign arid = 4'd0;
   
    assign araddr = req_addr;
    assign arvalid = resetn && (state == MISS);
    assign rready = resetn && (state == REFILL);//

//创建两套独立的标签 RAM 和数据 bank，就是实例化两路cache
    lab3_cache_way way0 (
        .clk(clk), .read_en(accept), .read_index(cpu_addr[11:5]),
        .read_tag(rd_tag0), .read_line(rd_line0),
        .tag_write(refill_done && !victim),
        .write_tag(req_addr[31:12]), .write_index(req_index),
        .data_write(refill_fire && !victim),
        .write_bank(refill_bank), .write_data(rdata)
    );
    lab3_cache_way way1 (
        .clk(clk), .read_en(accept), .read_index(cpu_addr[11:5]),
        .read_tag(rd_tag1), .read_line(rd_line1),
        .tag_write(refill_done && victim),
        .write_tag(req_addr[31:12]), .write_index(req_index),
        .data_write(refill_fire && victim),
        .write_bank(refill_bank), .write_data(rdata)
    );

//复位和锁存
    always @(posedge clk) begin
        if (!resetn) begin
            state <= IDLE;
            req_addr <= 32'b0;
            victim <= 1'b0;
            refill_count <= 3'b0;
            valid0 <= 128'b0;
            valid1 <= 128'b0;
            rd_valid0 <= 1'b0;
            rd_valid1 <= 1'b0;
            lru <= 128'b0;
        end else begin
            //本周期接受新请求的话就送两路RAM
            if (accept) begin
                req_addr <= cpu_addr;
                rd_valid0 <= valid0[cpu_addr[11:5]];
                rd_valid1 <= valid1[cpu_addr[11:5]];
            end
    //空闲、命中、缺失处理
            case (state)
                IDLE: if (accept) state <= LOOKUP;
                LOOKUP: begin
                    if (hit) begin
                        lru[req_index] <= hit0 ? 1'b1 : 1'b0;
                        state <= accept ? LOOKUP : IDLE;
                    end else begin//没命中就进入缺失分支
                        victim <= !rd_valid0 ? 1'b0 :
                                  !rd_valid1 ? 1'b1 : lru[req_index];
                        refill_count <= 3'b0;
                        state <= MISS;
                    end
                end
                MISS: if (arready) state <= REFILL;
                REFILL: if (refill_fire) begin
                    refill_count <= refill_count + 3'd1;
                    if (rlast) begin
                        if (victim) valid1[req_index] <= 1'b1;
                        else        valid0[req_index] <= 1'b1;
                        lru[req_index] <= !victim;
                        state <= IDLE;
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end
    
endmodule

//	每一路的标签 RAM 和八个数据 bank
module lab3_cache_way (
    input wire clk,
    input wire read_en,
    input wire [6:0] read_index,
    output wire [19:0] read_tag,
    output wire [255:0] read_line,
    input wire tag_write,
    input wire [19:0] write_tag,
    input wire [6:0] write_index,
    input wire data_write,
    input wire [2:0] write_bank,
    input wire [31:0] write_data
);
//每一路包含一个标签RAM
    lab3_cache_ram #(.WIDTH(20)) tag_ram (
        .clk(clk), .read_en(read_en), .read_addr(read_index),
        .read_data(read_tag), .write_en(tag_write),
        .write_addr(write_index), .write_data(write_tag)
    );
//每一路包含的8个数据bank
    genvar bank;
    generate for (bank = 0; bank < 8; bank = bank + 1) begin: banks
        lab3_cache_ram #(.WIDTH(32)) data_ram (
            .clk(clk), .read_en(read_en), .read_addr(read_index),
            .read_data(read_line[bank*32 +: 32]),//同时接受一个read_index，分别连接便可读取整行
            .write_en(data_write && (write_bank == bank)),//回填时可以一次写一个字
            .write_addr(write_index), .write_data(write_data)
        );
    end endgenerate
endmodule// 某个 index 对应的完整内容：一个 valid + 一个 tag + 八个数据字

//	同步 Block RAM，上升沿完成读写
module lab3_cache_ram #(parameter WIDTH = 32) (
    input wire clk,
    input wire read_en,
    input wire [6:0] read_addr,
    output reg [WIDTH-1:0] read_data,
    input wire write_en,
    input wire [6:0] write_addr,
    input wire [WIDTH-1:0] write_data
);
    (* ram_style = "block" *) reg [WIDTH-1:0] mem [0:127];
    always @(posedge clk) begin
        if (write_en) mem[write_addr] <= write_data;
        else if (read_en) read_data <= mem[read_addr];//执行同步读取的代码
    end
endmodule
