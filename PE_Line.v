// Description: PE_Line 这一层没有数据复用，优化导致本阶段需要两拍，PE内一拍，优化还需要一拍
// 在本级进行求和，将输出数据量压缩8倍，节约后续的寄存器开销
// 近似计算的数据不再参与求和，主要验证功能开销
//8个PE, 可以完成8个fp16累加或者32个int4累加

module PE_Line #(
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
  	input                                       clk,
    input                                       rst_n		,
    input										datatype	,
	input [ PE_NUM * PE_IN_WIDTH - 1 : 0 ]        src_a     ,//i
    input [ PE_NUM * PE_IN_WIDTH - 1 : 0 ]        src_b     ,//w
    input [ PE_NUM * PE_IN_AXU - 1 : 0 ]        aux         ,
    output [ PE_NUM * PE_OUT_WIDTH/2 - 1 : 0 ]       dst_aux  ,
    output [ PE_NUM - 1 : 0 ]       mask,
    output [ PE_OUT_WIDTH - 1 : 0 ]       dst
);



	//一维输入 -> 二维
    wire [ PE_IN_WIDTH - 1 : 0 ] src_a_w [ PE_NUM - 1 : 0 ];
    wire [ PE_IN_WIDTH - 1 : 0 ] src_b_w [ PE_NUM - 1 : 0 ];
    genvar k;
    generate
        for( k = 0 ; k < PE_NUM ; k = k + 1 ) begin : Input_DIV
            assign src_a_w[k] = src_a[ ( k * PE_IN_WIDTH ) +: PE_IN_WIDTH ];
            assign src_b_w[k] = src_b[ ( k * PE_IN_WIDTH ) +: PE_IN_WIDTH ];
        end
    endgenerate


	//例化PE_Single
    wire [ PE_OUT_WIDTH - 1 : 0 ] dst_w [ PE_NUM - 1 : 0 ];
    genvar y;
    generate
        for( y = 0 ; y < PE_NUM ; y = y + 1 ) begin : PE_GEN
            PE #(
				.INT_WIDTH(INT_WIDTH),
				.EXP_WIDTH(EXP_WIDTH),
				.SIG_WIDTH(SIG_WIDTH),
				.IEEE_COMPLIANCE(IEEE_COMPLIANCE),
                .PE_IN_WIDTH(PE_IN_WIDTH),
                .PE_OUT_WIDTH(PE_OUT_WIDTH)
            ) Inst_PE
            (
				.clk        (clk)			,
                .rst_n      (rst_n)			,
                .datatype	(datatype)			,
                .src_a  	(src_a_w[y])    ,
                .src_b  	(src_b_w[y])    ,
                .dst    	(dst_w[y])
            );

        end
    endgenerate

    //加法器树

    //浮点
    wire [15:0] sum8_fp16;

    fp16_add8_pipeline u_addtree (
    .clk    (clk),
    .rst_n  (rst_n),
    .in0    (dst_w[0][15:0]),
    .in1    (dst_w[1][15:0]),
    .in2    (dst_w[2][15:0]),
    .in3    (dst_w[3][15:0]),
    .in4    (dst_w[4][15:0]),
    .in5    (dst_w[5][15:0]),
    .in6    (dst_w[6][15:0]),
    .in7    (dst_w[7][15:0]),
    .sum8   (sum8_fp16)
);

    //整型
    wire [31:0] sum32;

    int8_add32_pipeline u_adder32 (
    .clk   (clk),
    .rst_n (rst_n),
    .in0  (dst_w[0][ 7: 0]),
    .in1  (dst_w[0][15: 8]),
    .in2  (dst_w[0][23:16]),
    .in3  (dst_w[0][31:24]),
    .in4  (dst_w[1][ 7: 0]),
    .in5  (dst_w[1][15: 8]),
    .in6  (dst_w[1][23:16]),
    .in7  (dst_w[1][31:24]),
    .in8  (dst_w[2][ 7: 0]),
    .in9  (dst_w[2][15: 8]),
    .in10 (dst_w[2][23:16]),
    .in11 (dst_w[2][31:24]),
    .in12 (dst_w[3][ 7: 0]),
    .in13 (dst_w[3][15: 8]),
    .in14 (dst_w[3][23:16]),
    .in15 (dst_w[3][31:24]),
    .in16 (dst_w[4][ 7: 0]),
    .in17 (dst_w[4][15: 8]),
    .in18 (dst_w[4][23:16]),
    .in19 (dst_w[4][31:24]),
    .in20 (dst_w[5][ 7: 0]),
    .in21 (dst_w[5][15: 8]),
    .in22 (dst_w[5][23:16]),
    .in23 (dst_w[5][31:24]),
    .in24 (dst_w[6][ 7: 0]),
    .in25 (dst_w[6][15: 8]),
    .in26 (dst_w[6][23:16]),
    .in27 (dst_w[6][31:24]),
    .in28 (dst_w[7][ 7: 0]),
    .in29 (dst_w[7][15: 8]),
    .in30 (dst_w[7][23:16]),
    .in31 (dst_w[7][31:24]),
    .sum32(sum32)
);
    

    //相似向量加速计算技术实现
    wire [ 8 - 1 : 0 ] aux_ele [ PE_NUM - 1 : 0 ];//8bit aux元素
    reg [ PE_OUT_WIDTH/2 - 1 : 0 ] aux_ele_dst [ PE_NUM - 1 : 0 ];//aux通道的输出
    wire [ SIG_WIDTH - 1 : 0 ] src_b_sig [ PE_NUM - 1 : 0 ];//提取src_b(weight)的尾数, 7bit x 8个PE
    reg signed [ PE_OUT_WIDTH/2 - 1: 0 ] sig_mid [ PE_NUM - 1 : 0 ];

    genvar t;
    generate
        for( t = 0 ; t < PE_NUM ; t = t + 1 ) begin : AUX_DIV
            assign aux_ele[t] = {1'b1,aux[ ( t * PE_IN_AXU ) +: PE_IN_AXU ]};//每个PE分配一个aux元素
            assign src_b_sig[t] = src_b_w[t][SIG_WIDTH-1:0];//每个PE分配src_b的尾数
        end
    endgenerate

    wire signed [ 11 : 0 ] booth_code_proto [ PE_NUM - 1 : 0 ];
    wire signed [ 11 : 0 ] booth_code_aux [ PE_NUM - 1 : 0 ];
    reg [ PE_NUM - 1 : 0 ] opt_mask;
    reg signed [ 2 : 0 ] aux_ele_dst_sig [ PE_NUM - 1 : 0 ];

    genvar p;
    generate
        for( p = 0 ; p < PE_NUM ; p = p + 1 ) begin : PE_OPT
            booth_radix4_encoder BRE_Proto (
                .multiplier({1'b1,src_a_w[p][SIG_WIDTH-1:0]}),
                .booth_code_flat(booth_code_proto[p])
            );
            booth_radix4_encoder BRE_Aux (
                .multiplier(aux_ele[p]),
                .booth_code_flat(booth_code_aux[p])
            );
        end
    endgenerate
    

    reg signed [ 11 : 0 ] booth_code_proto_r [ PE_NUM - 1 : 0 ];
    reg signed [ 11 : 0 ] booth_code_aux_r [ PE_NUM - 1 : 0 ];
    reg [ SIG_WIDTH - 1 : 0 ] src_b_sig_r [ PE_NUM - 1 : 0 ];


    integer ss;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (ss = 0; ss < PE_NUM; ss = ss + 1) begin
                booth_code_proto_r[ss] <= '0;
                booth_code_aux_r[ss] <= '0;
                src_b_sig_r[ss] <= '0;
            end
        end else begin
            for (ss = 0; ss < PE_NUM; ss = ss + 1) begin
                booth_code_proto_r[ss] <= booth_code_proto[ss];
                booth_code_aux_r[ss] <= booth_code_aux[ss];
                src_b_sig_r[ss] <= src_b_sig[ss];
            end
        end
    end

    integer b;
    always @(*) begin
        for (b = 0; b < PE_NUM; b = b + 1) begin
            if  (booth_code_proto_r[b] == booth_code_aux_r[b]) begin
                opt_mask[b] = 1'b1;
                aux_ele_dst[b] = dst_w[b][15:0];
            end else if (booth_code_proto_r[b][11:3] == booth_code_aux_r[b][11:3]) begin
                aux_ele_dst_sig[b] = $signed(booth_code_aux_r[b][2:0]) - $signed(booth_code_proto_r[b][2:0]);
                sig_mid[b] = {1'b0,src_b_sig_r[b]} * aux_ele_dst_sig[b] + ({1'b0, dst_w[b][SIG_WIDTH-1:0]}<<8);
                case(sig_mid[b][15:14]) 
                    2'b00: aux_ele_dst[b] = {$unsigned(dst_w[b][SIG_WIDTH + EXP_WIDTH : SIG_WIDTH]), sig_mid[b][13:7]};
                    2'b01: aux_ele_dst[b] = {$unsigned(dst_w[b][SIG_WIDTH + EXP_WIDTH : SIG_WIDTH])+1, sig_mid[b][13:7]};
                    2'b10: aux_ele_dst[b] = {$unsigned(dst_w[b][SIG_WIDTH + EXP_WIDTH : SIG_WIDTH])+2, sig_mid[b][13:7]};
                    2'b11: aux_ele_dst[b] = {$unsigned(dst_w[b][SIG_WIDTH + EXP_WIDTH : SIG_WIDTH])+3, sig_mid[b][13:7]};
                    default: aux_ele_dst[b] = 0;
                endcase
                opt_mask[b] = 1'b1;       
            end else begin
                opt_mask[b] = 1'b0;
                aux_ele_dst[b] = 16'b0;
            end
        end
    end






    //打一拍流水线化//三拍以对齐加法器树
    reg [PE_OUT_WIDTH/2-1:0] dst_aux_r0 [PE_NUM-1:0];
    reg [PE_OUT_WIDTH/2-1:0] dst_aux_r1 [PE_NUM-1:0];
    reg [PE_OUT_WIDTH/2-1:0] dst_aux_r2 [PE_NUM-1:0];
    reg [PE_NUM-1:0] mask_r0;
    reg [PE_NUM-1:0] mask_r1;
    reg [PE_NUM-1:0] mask_r2;
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < PE_NUM; i = i + 1) begin
                dst_aux_r0[i] <= {PE_OUT_WIDTH/2{1'b0}};
                dst_aux_r1[i] <= {PE_OUT_WIDTH/2{1'b0}};
                dst_aux_r2[i] <= {PE_OUT_WIDTH/2{1'b0}};
                mask_r0[i] <= 1'b0;
                mask_r1[i] <= 1'b0;
                mask_r2[i] <= 1'b0;
            end
        end else begin
            for (i = 0; i < PE_NUM; i = i + 1) begin
                dst_aux_r0[i] <= aux_ele_dst[i];    // 第一拍
                dst_aux_r1[i] <= dst_aux_r0[i];     // 第二拍
                dst_aux_r2[i] <= dst_aux_r1[i];     // 第三拍
                mask_r0[i]    <= opt_mask[i];
                mask_r1[i]    <= mask_r0[i];
                mask_r2[i]    <= mask_r1[i];
            end
        end
    end

	//二维 -> 一维输出
	genvar m;
    generate
        for( m = 0 ; m < PE_NUM ; m = m + 1 ) begin : Output_DIV
            assign dst_aux[ ( m * PE_OUT_WIDTH/2 ) +: PE_OUT_WIDTH/2 ] = dst_aux_r2[m];//at the second delay
        end
    endgenerate

    assign mask = mask_r2;
    assign dst = (datatype == 1'b0) ? sum32 : {16'b0, sum8_fp16};
    //assign dst_aux = dst_aux_r2;

endmodule

