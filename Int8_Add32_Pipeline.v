module int8_add32_pipeline (
    input clk,
    input rst_n,
    input signed [7:0] in0,
    input signed [7:0] in1,
    input signed [7:0] in2,
    input signed [7:0] in3,
    input signed [7:0] in4,
    input signed [7:0] in5,
    input signed [7:0] in6,
    input signed [7:0] in7,
    input signed [7:0] in8,
    input signed [7:0] in9,
    input signed [7:0] in10,
    input signed [7:0] in11,
    input signed [7:0] in12,
    input signed [7:0] in13,
    input signed [7:0] in14,
    input signed [7:0] in15,
    input signed [7:0] in16,
    input signed [7:0] in17,
    input signed [7:0] in18,
    input signed [7:0] in19,
    input signed [7:0] in20,
    input signed [7:0] in21,
    input signed [7:0] in22,
    input signed [7:0] in23,
    input signed [7:0] in24,
    input signed [7:0] in25,
    input signed [7:0] in26,
    input signed [7:0] in27,
    input signed [7:0] in28,
    input signed [7:0] in29,
    input signed [7:0] in30,
    input signed [7:0] in31,
    output reg signed [31:0] sum32
);

// ---------- 第1级：32路int8输入，8组求和 ----------
reg signed [31:0] partial_sum_1 [7:0];
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        partial_sum_1[0] <= 0;
        partial_sum_1[1] <= 0;
        partial_sum_1[2] <= 0;
        partial_sum_1[3] <= 0;
        partial_sum_1[4] <= 0;
        partial_sum_1[5] <= 0;
        partial_sum_1[6] <= 0;
        partial_sum_1[7] <= 0;
    end else begin
        partial_sum_1[0] <= $signed(in0)  + $signed(in1)  + $signed(in2)  + $signed(in3);
        partial_sum_1[1] <= $signed(in4)  + $signed(in5)  + $signed(in6)  + $signed(in7);
        partial_sum_1[2] <= $signed(in8)  + $signed(in9)  + $signed(in10) + $signed(in11);
        partial_sum_1[3] <= $signed(in12) + $signed(in13) + $signed(in14) + $signed(in15);
        partial_sum_1[4] <= $signed(in16) + $signed(in17) + $signed(in18) + $signed(in19);
        partial_sum_1[5] <= $signed(in20) + $signed(in21) + $signed(in22) + $signed(in23);
        partial_sum_1[6] <= $signed(in24) + $signed(in25) + $signed(in26) + $signed(in27);
        partial_sum_1[7] <= $signed(in28) + $signed(in29) + $signed(in30) + $signed(in31);
    end
end

// ---------- 第2级：8组求和，变成2组 ----------
reg signed [31:0] partial_sum_2 [1:0];
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        partial_sum_2[0] <= 0;
        partial_sum_2[1] <= 0;
    end else begin
        partial_sum_2[0] <= partial_sum_1[0] + partial_sum_1[1] + partial_sum_1[2] + partial_sum_1[3];
        partial_sum_2[1] <= partial_sum_1[4] + partial_sum_1[5] + partial_sum_1[6] + partial_sum_1[7];
    end
end

// ---------- 第3级：2组求和，得最终结果 ----------
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        sum32 <= 0;
    end else begin
        sum32 <= partial_sum_2[0] + partial_sum_2[1];
    end
end

endmodule