`ifndef CPU_H
    `define CPU_H

    // 各流水段之间传递的总线位宽定义
    `define IF_TO_ID_BUS_WIDTH    96     // pc + instruction + predicted next PC
    `define ID_TO_EXE_BUS_WIDTH   155    // ID -> EXE 总线位宽（alu_op 扩为 13 位后）
    `define EXE_TO_MEM_BUS_WIDTH  71     // EXE -> MEM 总线位宽
    `define MEM_TO_WB_BUS_WIDTH   70     // MEM -> WB 总线位宽
    `define WB_TO_ID_BUS_WIDTH    38     // WB -> ID 总线位宽（寄存器写回信息）
    `define ID_TO_IF_BUS_WIDTH   100     // redirect + predictor training
    `define BYPASS_BUS_WIDTH      38     // 旁路总线位宽（写使能 + 写地址 + 写数据）
`endif
