module fp16_add8_pipeline #(
    parameter SIG_WIDTH = 7,
    parameter EXP_WIDTH = 8,
    parameter IEEE_COMPLIANCE = 0
)(
    input                  clk,
    input                  rst_n,
    input  [15:0]          in0,
    input  [15:0]          in1,
    input  [15:0]          in2,
    input  [15:0]          in3,
    input  [15:0]          in4,
    input  [15:0]          in5,
    input  [15:0]          in6,
    input  [15:0]          in7,
    output reg [15:0]      sum8
);

// 一级：in0+in1, in2+in3, in4+in5, in6+in7
wire [15:0] sum0_1, sum2_3, sum4_5, sum6_7;
DW_fp_add #(SIG_WIDTH, EXP_WIDTH, IEEE_COMPLIANCE) u_sum0_1 (.a(in0), .b(in1), .rnd(3'b000), .z(sum0_1), .status());
DW_fp_add #(SIG_WIDTH, EXP_WIDTH, IEEE_COMPLIANCE) u_sum2_3 (.a(in2), .b(in3), .rnd(3'b000), .z(sum2_3), .status());
DW_fp_add #(SIG_WIDTH, EXP_WIDTH, IEEE_COMPLIANCE) u_sum4_5 (.a(in4), .b(in5), .rnd(3'b000), .z(sum4_5), .status());
DW_fp_add #(SIG_WIDTH, EXP_WIDTH, IEEE_COMPLIANCE) u_sum6_7 (.a(in6), .b(in7), .rnd(3'b000), .z(sum6_7), .status());

// 一级寄存器
reg [15:0] sum0_1_r, sum2_3_r, sum4_5_r, sum6_7_r;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        sum0_1_r <= 16'd0;
        sum2_3_r <= 16'd0;
        sum4_5_r <= 16'd0;
        sum6_7_r <= 16'd0;
    end else begin
        sum0_1_r <= sum0_1;
        sum2_3_r <= sum2_3;
        sum4_5_r <= sum4_5;
        sum6_7_r <= sum6_7;
    end
end

// 二级：sum0_1_r+sum2_3_r, sum4_5_r+sum6_7_r
wire [15:0] sum01_23, sum45_67;
DW_fp_add #(SIG_WIDTH, EXP_WIDTH, IEEE_COMPLIANCE) u_sum01_23 (.a(sum0_1_r), .b(sum2_3_r), .rnd(3'b000), .z(sum01_23), .status());
DW_fp_add #(SIG_WIDTH, EXP_WIDTH, IEEE_COMPLIANCE) u_sum45_67 (.a(sum4_5_r), .b(sum6_7_r), .rnd(3'b000), .z(sum45_67), .status());

// 二级寄存器
reg [15:0] sum01_23_r, sum45_67_r;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        sum01_23_r <= 16'd0;
        sum45_67_r <= 16'd0;
    end else begin
        sum01_23_r <= sum01_23;
        sum45_67_r <= sum45_67;
    end
end

// 三级：sum01_23_r + sum45_67_r
wire [15:0] sum_final;
DW_fp_add #(SIG_WIDTH, EXP_WIDTH, IEEE_COMPLIANCE) u_sum_final (.a(sum01_23_r), .b(sum45_67_r), .rnd(3'b000), .z(sum_final), .status());

// 三级寄存器（输出寄存器）
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        sum8 <= 16'd0;
    end else begin
        sum8 <= sum_final;
    end
end

endmodule