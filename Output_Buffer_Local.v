//output_buffer_local
//每当从上游接受REPEAT_NUM组数据后,向下游发出valid信号

module Output_Buffer_Local #(
	parameter NUM = 32,
	parameter WIDTH = 32,
	parameter EXP_WIDTH = 8,
	parameter SIG_WIDTH = 7,
	parameter IEEE_COMPLIANCE = 0
)
(
    input                       clk         ,
    input                       rstn            ,
    input			enable		,
    input			aux_en		,

    //valid-ready protocol
    input                       valid_pre       ,//always 1
    output                      ready_pre       ,
    output                      valid_nxt       ,
    input                       ready_nxt       ,
    
	//CTR signal
	input  [ 7 : 0 ]       inner_cycles,//inner_cycle
    input  [ 7 : 0 ]       right_cycles,
    input  [ 7 : 0 ]       left_cycles,
    input                  datatype,

	//data transfer
    input [ NUM * WIDTH - 1 : 0 ]     src       ,//1k
    input [ NUM * WIDTH * 5 - 1 : 0 ] 	aux_src,//include mask and aux_dst, 5k(256b + 4k)
    output [ NUM * WIDTH * 2 - 1 : 0 ]        dst//2k
);

	wire [ 7 : 0 ] REPEAT_NUM = aux_en ? 3 : inner_cycles;//REPEAT_NUM = 3 if aux_en

	reg [ NUM * WIDTH - 1 : 0 ] src_r;
	reg [ NUM * WIDTH * 5 - 1 : 0 ] aux_src_r;

	//计数器,在 0-REPEAT_NUM-1 间循环
	reg [ 15 : 0 ] cnt;
	always @ (posedge clk or negedge rstn) begin
		if( !rstn ) begin//async reset			
			cnt <= 16'd0; src_r <= 0; aux_src_r <= 0;
		end
		else if(!enable) begin//enable-driven reset
			cnt <= 16'd0; src_r <= 0; aux_src_r <= 0;
		end
		else if( valid_pre & ready_pre) begin//new data received
			if(cnt == 0 & aux_en) begin
				src_r <= src;
				aux_src_r <= aux_src;
				cnt <= cnt + 1;
			end

			if(~aux_en) begin
				if( cnt == REPEAT_NUM - 1 )
					cnt <= 16'd0;
				else
					cnt <= cnt + 1;
			end
		end
		else
			cnt <= cnt;
	end

	reg [ 1 : 0 ] cnt1;	
	always @(posedge clk or negedge rstn) begin
		if(!rstn) 
			cnt1 <= 0;
		else if(!enable)
			cnt1 <= 0;
		else if(valid_nxt & ready_nxt & aux_en) begin//next stage receive data
			cnt1 <= (cnt1 == 3) ? cnt1 : cnt1 + 1;
		end
		else
			cnt1 <= cnt1;
	end



	//输入一维 -> 二维
	wire signed [ WIDTH - 1 : 0 ] src_tmp_w [ NUM - 1 : 0 ];
	genvar i;
	generate
		for( i = 0 ; i < NUM ; i = i + 1 ) begin
			assign src_tmp_w[i] = src[ (i * WIDTH) +: WIDTH ];
		end
	endgenerate



	wire signed [ 2 * NUM * WIDTH - 1 : 0 ] dst_reg_w;//2k
	wire signed [ NUM * WIDTH - 1 : 0 ] src_reg_nonaux_w;//1k
	
	//register输出一维 -> 二维
	wire signed [ WIDTH - 1 : 0 ] dst_reg_tmp_w [ NUM - 1 : 0 ];
	genvar j;
	generate
		for( j = 0 ; j < NUM ; j = j + 1 ) begin
			assign dst_reg_tmp_w[j] = dst_reg_w[ (j * WIDTH) +: WIDTH ];
		end
	endgenerate

	//register输入
	wire signed [ WIDTH - 1 : 0 ] src_reg_tmp_int_w [ NUM - 1 : 0 ];
	wire signed [ WIDTH - 1 : 0 ] src_reg_tmp_fp_w [ NUM - 1 : 0 ];
	genvar k;
	generate
		for( k = 0 ; k < NUM ; k = k + 1 ) begin//cnt = 0时自带复位
			assign src_reg_tmp_int_w[k] = ( cnt == 0 ) ? $signed(src_tmp_w[k]) : ($signed(src_tmp_w[k]) + $signed(dst_reg_tmp_w[k]));
			
			//as for float, only lower 16 bits computed
			DW_fp_add #(
                .sig_width(SIG_WIDTH),
                .exp_width(EXP_WIDTH),
                .ieee_compliance(IEEE_COMPLIANCE)
            ) Inst_DW_fp_add
            (
                .a(src_tmp_w[k][15:0]),
                .b((cnt == 0) ? 16'b0 : dst_reg_tmp_w[k][15:0]),
                .rnd(3'd0),
                .z(src_reg_tmp_fp_w[k][15:0]),
                .status()
            );
		end
	endgenerate
	
	genvar m;
    generate
        for( m = 0 ; m < NUM ; m = m + 1 ) begin
			//assign src_reg_w[ (m * WIDTH) +: WIDTH ] = 	(sel == 2'b01) ? src_reg_tmp_int_w[m] : 
			//											(sel == 2'b10) ? src_reg_tmp_fp_w[m] : 0;
			assign src_reg_nonaux_w[ (m * WIDTH) +: WIDTH ] = 	(datatype == 1'b0) ? src_reg_tmp_int_w[m] : 
									(datatype == 1'b1) ? {{WIDTH/2 {1'b0}},src_reg_tmp_fp_w[m][0 +: WIDTH/2]} : 0;
        end
    endgenerate

	wire signed [ 2 * NUM * WIDTH - 1 : 0 ] src_reg_aux_w;//2k
	assign src_reg_aux_w = 	(cnt1 == 0) ? {aux_src_r[0 +: 1024], src_r} : 
				(cnt1 == 1) ? aux_src_r[ 1024 +: 2048] : aux_src_r[ 3072 +: 2048 ];
	
	
	wire signed [ 2 * NUM * WIDTH - 1 : 0 ] src_reg_w;//2k
	//attention: high half bits zeroed
	assign src_reg_w = aux_en ? src_reg_aux_w : {1024'b0, src_reg_nonaux_w};//select according to aux


	wire valid_nxt_reg_w;
	wire ready_nxt_reg_w;
	register #(//2k bit register
                .NUM(NUM*2),
                .WIDTH(WIDTH)
            ) Inst_register
            (
                .clk        (clk),
                .rstn       (rstn),

                .valid_pre  (valid_pre),//always 1
                .ready_pre  (ready_pre),
                .valid_nxt  (valid_nxt_reg_w),
                .ready_nxt  (ready_nxt_reg_w),

                .src        (src_reg_w),
                .dst        (dst_reg_w)
            );


	//wire [ NUM * WIDTH - 1 : 0 ] dst_int;
	//genvar n;
	//generate
	//	for( n = 0 ; n < NUM ; n = n + 1 ) begin
	//		assign dst_int[(n*WIDTH) +: WIDTH] = dst_reg_tmp_w[n];
	//	end
	//endgenerate
	
	//assign dst = 	(sel == 2'b01) ? dst_int :
	//				(sel == 2'b10) ? dst_reg_w : 0;
	//assign dst = 	(datatype == 1'b0) ? dst_int :
	//				(datatype == 1'b1) ? dst_reg_w : 0;

	assign dst = aux_en ? src_reg_w : dst_reg_w;

	//assign valid_nxt = ( cnt == 0 ) ? valid_nxt_reg_w & enable : 0;
	//assign valid_nxt = 	(aux_en) ? (valid_nxt_reg_w & enable) :
	//			(valid_nxt_reg_w & enable & (cnt == 0));

	reg valid_nxt_r;
	always @(posedge clk or negedge rstn) begin
		if(~rstn) 
			valid_nxt_r <= 0;
		else if(~aux_en & enable & cnt == REPEAT_NUM - 1) 
			valid_nxt_r <= 1;
		else if(aux_en & enable)
			valid_nxt_r <= 1;
		else
			valid_nxt_r <= 0;
	end
	
	assign valid_nxt = valid_nxt_r & enable;	

	assign ready_nxt_reg_w = ( cnt == 0 ) ? ready_nxt : 1;

endmodule
