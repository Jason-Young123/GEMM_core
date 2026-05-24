module GEMM_Core #(
    parameter PE_GROUP_NUM    = 4,
    parameter PE_LINE_NUM     = 8,
    parameter PE_NUM          = 8,
    parameter INT_WIDTH       = 4,
    parameter EXP_WIDTH       = 8,
    parameter SIG_WIDTH       = 7,
    parameter IEEE_COMPLIANCE = 0,
    parameter PE_IN_WIDTH     = 16,
    parameter PE_IN_AXU       = 7,
    parameter PE_OUT_WIDTH    = 32
)
(
    input  clk,
    input  rst_n,
    input  datatype,
    
    //valid-ready protocol
    input                   valid_pre  ,
    output                  ready_pre  ,
    output                  valid_nxt      ,
    input                   ready_nxt      ,
	
    input					aux_en,	

    // 每个PE_Group一份src_a
    input  [PE_GROUP_NUM*PE_NUM*PE_IN_WIDTH-1:0] src_a,
    // src_b所有PE_Group共享
    input  [PE_LINE_NUM*PE_NUM*PE_IN_WIDTH-1:0]  src_b,
    // 每个PE_Group一份aux
    input  [PE_GROUP_NUM*PE_NUM*PE_IN_AXU-1:0]   aux,

    output [PE_GROUP_NUM*PE_LINE_NUM*PE_OUT_WIDTH-1:0]                dst,
    output [PE_GROUP_NUM*PE_LINE_NUM*PE_NUM-1:0]                      mask,
    output [PE_GROUP_NUM*PE_LINE_NUM*PE_NUM*(PE_OUT_WIDTH/2)-1:0]     aux_dst
);

    // 中间结果线网定义
    wire [PE_LINE_NUM*PE_OUT_WIDTH-1:0]                 dst_w     [PE_GROUP_NUM-1:0];
    wire [PE_LINE_NUM*PE_NUM-1:0]                       mask_w    [PE_GROUP_NUM-1:0];
    wire [PE_LINE_NUM*PE_NUM*(PE_OUT_WIDTH/2)-1:0]      aux_dst_w [PE_GROUP_NUM-1:0];

    //gated aux controlled by aux_en
    wire [PE_GROUP_NUM*PE_NUM*PE_IN_AXU-1:0]   aux_input = aux_en ? aux : {PE_GROUP_NUM*PE_NUM*PE_IN_AXU {1'b0}};

    genvar i;
    generate
        for(i=0; i<PE_GROUP_NUM; i=i+1) begin : GEN_PE_GROUP
            PE_Group #(
                .PE_LINE_NUM(PE_LINE_NUM),
                .PE_NUM(PE_NUM),
                .INT_WIDTH(INT_WIDTH),
                .EXP_WIDTH(EXP_WIDTH),
                .SIG_WIDTH(SIG_WIDTH),
                .IEEE_COMPLIANCE(IEEE_COMPLIANCE),
                .PE_IN_WIDTH(PE_IN_WIDTH),
                .PE_IN_AXU(PE_IN_AXU),
                .PE_OUT_WIDTH(PE_OUT_WIDTH)
            ) u_PE_Group (
                .clk      (clk),
                .rst_n    (rst_n),
                .datatype (datatype),
                // 分发src_a
                .src_a    (src_a[(i*PE_NUM*PE_IN_WIDTH) +: (PE_NUM*PE_IN_WIDTH)]),
                // 所有PE_Group共用src_b
                .src_b    (src_b),
                // 分发aux
                .aux      (aux_input[(i*PE_NUM*PE_IN_AXU) +: (PE_NUM*PE_IN_AXU)]),
                .dst      (dst_w[i]),
                .mask     (mask_w[i]),
                .aux_dst  (aux_dst_w[i])
            );
        end
    endgenerate

    // 输出拼接
    genvar j;
    generate
        for(j=0; j<PE_GROUP_NUM; j=j+1) begin : OUTPUT_MAP
            assign dst[(j*PE_LINE_NUM*PE_OUT_WIDTH) +: (PE_LINE_NUM*PE_OUT_WIDTH)] = dst_w[j];
            assign mask[(j*PE_LINE_NUM*PE_NUM) +: (PE_LINE_NUM*PE_NUM)] = mask_w[j];
            assign aux_dst[(j*PE_LINE_NUM*PE_NUM*(PE_OUT_WIDTH/2)) +: (PE_LINE_NUM*PE_NUM*(PE_OUT_WIDTH/2))] = aux_dst_w[j];
        end
    endgenerate



	//register inserted
	register
    #(
        .NUM(1),
        .WIDTH(1)
    ) Inst_register
    (
        .clk        (clk),
        .rstn       (rst_n),

        .valid_pre  (valid_pre),
        .ready_pre  (ready_pre),
        .valid_nxt  (valid_nxt),
        .ready_nxt  (ready_nxt),

        .src        (1'b0),
        .dst        ()//unused
    );



endmodule
