//int4或fp16
//datatype = 1'b0: int4 x int4 = int8
//datatype = 1'b1: fp16 x fp16 = fp16
//使用输入门控的方式降低动态计算功耗，确保一种计算进行时，另一种不发生翻转

module PE #(
    parameter INT_WIDTH      = 4,
    parameter EXP_WIDTH      = 8,
    parameter SIG_WIDTH      = 7,
    parameter IEEE_COMPLIANCE= 0,
    parameter PE_IN_WIDTH    = 16,
    parameter PE_OUT_WIDTH   = 32
)
(
    input                               clk,
    input                               rst_n,
    input                               datatype,
    input  [PE_IN_WIDTH-1:0]            src_a,
    input  [PE_IN_WIDTH-1:0]            src_b,
    output reg [PE_OUT_WIDTH-1:0]       dst
);

    // 输入门控：整型和浮点输入门控
    wire [PE_IN_WIDTH-1:0] src_a_int = (datatype == 1'b0) ? src_a : {PE_IN_WIDTH{1'b0}};
    wire [PE_IN_WIDTH-1:0] src_b_int = (datatype == 1'b0) ? src_b : {PE_IN_WIDTH{1'b0}};
    wire [PE_IN_WIDTH-1:0] src_a_fp  = (datatype == 1'b1) ? src_a : {PE_IN_WIDTH{1'b0}};
    wire [PE_IN_WIDTH-1:0] src_b_fp  = (datatype == 1'b1) ? src_b : {PE_IN_WIDTH{1'b0}};

    // int计算
    wire signed [INT_WIDTH-1:0]   int4_0_l = $signed(src_a_int[INT_WIDTH-1:0]);
    wire signed [INT_WIDTH-1:0]   int4_0_r = $signed(src_b_int[INT_WIDTH-1:0]);
    wire signed [2*INT_WIDTH-1:0] dst_0    = int4_0_l * int4_0_r;

    wire signed [INT_WIDTH-1:0]   int4_1_l = $signed(src_a_int[INT_WIDTH*2-1:INT_WIDTH]);
    wire signed [INT_WIDTH-1:0]   int4_1_r = $signed(src_b_int[INT_WIDTH*2-1:INT_WIDTH]);
    wire signed [2*INT_WIDTH-1:0] dst_1    = int4_1_l * int4_1_r;

    wire signed [INT_WIDTH-1:0]   int4_2_l = $signed(src_a_int[INT_WIDTH*3-1:INT_WIDTH*2]);
    wire signed [INT_WIDTH-1:0]   int4_2_r = $signed(src_b_int[INT_WIDTH*3-1:INT_WIDTH*2]);
    wire signed [2*INT_WIDTH-1:0] dst_2    = int4_2_l * int4_2_r;

    wire signed [INT_WIDTH-1:0]   int4_3_l = $signed(src_a_int[INT_WIDTH*4-1:INT_WIDTH*3]);
    wire signed [INT_WIDTH-1:0]   int4_3_r = $signed(src_b_int[INT_WIDTH*4-1:INT_WIDTH*3]);
    wire signed [2*INT_WIDTH-1:0] dst_3    = int4_3_l * int4_3_r;

    // fp计算
    wire [SIG_WIDTH+EXP_WIDTH:0]  dst_fp;

    DW_fp_mult #(
        .sig_width(SIG_WIDTH),
        .exp_width(EXP_WIDTH),
        .ieee_compliance(IEEE_COMPLIANCE)
    ) Inst_DW_fp_mult (
        .a(src_a_fp),
        .b(src_b_fp),
        .rnd(3'd0),
        .z(dst_fp),
        .status()
    );

    // 输出选择
    wire [PE_OUT_WIDTH-1:0] dst_comb;
    assign dst_comb = (datatype == 1'b0) ? {dst_3, dst_2, dst_1, dst_0}
                                         : {16'b0, dst_fp};

    // 输出打一拍
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            dst <= {PE_OUT_WIDTH{1'b0}};
        else
            dst <= dst_comb;
    end

endmodule