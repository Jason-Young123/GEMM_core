//Group内包含8个PE_Line,每个PE_Line包含8个PE，提供64 FP16 及 256 Int4
//输入在PE Line之间共享，权重独立发送，该维度实现权重复用

module PE_Group #(
    parameter PE_LINE_NUM = 8,
    parameter PE_NUM = 8,
	parameter INT_WIDTH = 4,
    parameter EXP_WIDTH = 8,
    parameter SIG_WIDTH = 7,
    parameter IEEE_COMPLIANCE = 0,
    parameter PE_IN_WIDTH = 16,
    parameter PE_IN_AXU = 7,
    parameter PE_OUT_WIDTH = 32
)
(
	input 										clk,
    input 										rst_n		,
    input 														datatype,
    input [ ( PE_NUM * PE_IN_WIDTH ) - 1 : 0 ]            		src_a,//i Reuse between lines
    input [ PE_LINE_NUM * ( PE_NUM * PE_IN_WIDTH ) - 1 : 0 ]		src_b,//w
    input [ ( PE_NUM * PE_IN_AXU ) - 1 : 0 ]            		aux,//aux Reuse between lines


    output [ PE_LINE_NUM * PE_OUT_WIDTH  - 1 : 0 ]     dst,
    output [ PE_LINE_NUM * PE_NUM - 1 : 0 ]       mask,
    output [ PE_LINE_NUM * PE_NUM * ( PE_OUT_WIDTH / 2 ) - 1 : 0 ]       aux_dst
);


	//B每一列分配给不同Line,A在所有Line之间共享,Aux在所有line间共享

    wire [ PE_NUM * PE_IN_WIDTH - 1 : 0 ] src_b_w [ PE_LINE_NUM - 1 : 0 ];


	//B按列分配给每条line
    genvar k;//, j;
    generate
        for( k = 0 ; k < PE_LINE_NUM ; k = k + 1 ) begin
				assign src_b_w[k] = src_b[ ( k * PE_NUM * PE_IN_WIDTH ) +: ( PE_NUM * PE_IN_WIDTH ) ];
        	//end
		end
    endgenerate


	//例化PE_Line
    wire [ PE_OUT_WIDTH - 1 : 0 ] dst_w [ PE_LINE_NUM - 1 : 0 ];

    wire [ PE_NUM * PE_OUT_WIDTH/2 - 1 : 0 ] aux_dst_w [ PE_LINE_NUM - 1 : 0 ];
    wire [ PE_NUM - 1 : 0 ] mask_dst_w [ PE_LINE_NUM - 1 : 0 ];

    genvar i;
    generate
        for( i = 0 ; i < PE_LINE_NUM ; i = i + 1 ) begin
            PE_Line #(
                .PE_NUM(PE_NUM),
				.INT_WIDTH(INT_WIDTH),
				.EXP_WIDTH(EXP_WIDTH),
				.SIG_WIDTH(SIG_WIDTH),
				.IEEE_COMPLIANCE(IEEE_COMPLIANCE),
                .PE_IN_WIDTH(PE_IN_WIDTH),
                .PE_IN_AXU(PE_IN_AXU),
                .PE_OUT_WIDTH(PE_OUT_WIDTH)

            ) Inst_PE_Line
            (
               	.clk           (clk)			,
                .rst_n         (rst_n)			,
                .datatype		(datatype),
		
		.src_a          (src_a),
                .src_b          (src_b_w[i]),
                .aux            (aux),

                .dst_aux        (aux_dst_w[i]),
                .mask           (mask_dst_w[i]),
                .dst            (dst_w[i])
            );

        end
    endgenerate


	//输出映射
	genvar m;
    generate
        for( m = 0 ; m < PE_LINE_NUM ; m = m + 1 ) begin
            assign dst[ ( m * PE_OUT_WIDTH ) +: ( PE_OUT_WIDTH ) ] = dst_w[m];
            assign mask[(m*PE_NUM) +: PE_NUM] = mask_dst_w[m];
            assign aux_dst[(m*PE_NUM*PE_OUT_WIDTH/2) +: (PE_NUM*PE_OUT_WIDTH/2)] = aux_dst_w[m];
        end
    endgenerate


endmodule
