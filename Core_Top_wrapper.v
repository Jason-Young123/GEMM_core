//替换原始Core_Top_wrapper

module Core_Top_wrapper
#(//unused
    parameter   cfg_width   =   64  ,
    parameter   output_num  =   1   ,   
    parameter   block_cycles    =   1   ,
    parameter       input_width     =       16      ,
    parameter       weight_width    =       16      ,
    parameter       pe_number       =       8       ,
    parameter       output_width    =       16      ,
    parameter       pow_input_width =       7       ,
    parameter       entry_num       =       128     ,
    parameter       delta_width     =       4       ,
    parameter       pow_output_width        =       7       ,
    parameter       log_input_width =       7       ,   
    parameter       log_output_width        =       7   ,
    parameter   pe_line_num =   8   ,
    parameter   pe_group_num    =   16  ,
    parameter   output_buffer_select_width  =   5
)
(
	input			clk,
	input			rst_n,

	input			CTR_CORE_CONFIG_START_IN,//unused
	
	//接收cfg_data
	input  [63:0]   CTR_CORE_CONFIG_DATA_IN,
   	input           CTR_CORE_CONFIG_VALID_IN,
    output          CORE_CTR_CONFIG_READY_OUT,


	input           CTR_CORE_COMPUT_START_IN,
    output          CORE_CTR_COMPUT_DONE_OUT,


	//LBUFFER(aka src_a)
    input [2047:0]  LBUFFER_CORE_MAT_DATA_IN,
    input           LBUFFER_CORE_MAT_VALID_IN,
    output          CORE_LBUFFER_DATA_READY_OUT,

    //RBUFFER(aka src_b)
    input [1023:0]  RBUFFER_CORE_DATA_DATA_IN,
    input           RBUFFER_CORE_DATA_VALID_IN,
    output          CORE_RBUFFER_DATA_READY_OUT,


	//QKVB
    output          CORE_QB_DATA_VALID_OUT,
    input           QB_CORE_DATA_READY_IN,

    output          CORE_KB_DATA_VALID_OUT,
    input           KB_CORE_DATA_READY_IN,

    output          CORE_VB_DATA_VALID_OUT,
    input           VB_CORE_DATA_READY_IN,

	
	output [511:0]  CORE_BUFFER_DATA_OUT,

	input 			COMPRESS_START

);

	wire		aux_en;
	wire [ 7 : 0 ] 	inner_cycles;
	wire [ 7 : 0 ] 	right_cycles;
	wire [ 7 : 0 ] 	left_cycles;
	wire 			datatype;
	wire [ 4 : 0 ]	output_buffer_select;
	
	wire 		iBuffer_en;
	wire 		oBuffer_en;

	//input_buffer_local <=> GEMM_Core
	wire iBuffer_valid_GEMM;
	wire GEMM_ready_iBuffer;
	wire [ 3071 : 0 ] iBuffer_data_GEMM;//3k

	//GEMM_Core <=> output_buffer_local
	wire GEMM_valid_oBuffer;
	wire oBuffer_ready_GEMM;
	wire [ 1023 : 0 ] GEMM_data_oBuffer;//1k

	//output_buffer_local <=> p2s
	wire oBuffer_valid_p2s;
	wire p2s_ready_oBuffer;
	wire [ 2047 : 0 ] oBuffer_data_p2s;//2k output

	wire output_valid;

	//aux result, total 5k
	wire [ 255 : 0 ] mask;
	wire [ 4095 : 0 ] aux_dst;

	
	//Instance of Core_Ctrl
	Core_Ctrl Core_Ctrl_inst
	(
		.clk					(clk),
		.rstn					(rst_n),

		.core_start				(CTR_CORE_COMPUT_START_IN),
		.cfg_data				(CTR_CORE_CONFIG_DATA_IN),
		.cfg_valid				(CTR_CORE_CONFIG_VALID_IN),
		.cfg_done				(CORE_CTR_CONFIG_READY_OUT),

		.compute_done			(CORE_CTR_COMPUT_DONE_OUT),

		//to iBuffer
		.iBuffer_en			(iBuffer_en),
		.data_received			(iBuffer_valid_GEMM & GEMM_ready_iBuffer),

		//to Kernel_Array
		.aux_en				(aux_en),
		.inner_cycles			(inner_cycles),
		.right_cycles			(right_cycles),
		.left_cycles			(left_cycles),
		.datatype			(datatype),
		.output_buffer_select		(output_buffer_select),

		.oBuffer_en			(oBuffer_en),
		
		.result_s_out			(output_valid & (QB_CORE_DATA_READY_IN|KB_CORE_DATA_READY_IN|VB_CORE_DATA_READY_IN))
	);	


	//Instance of iBuffer
	Input_Buffer_Global #(
		.NUM					(64),
		.WIDTH					(16)
	) Input_Buffer_Global_inst
	(
		.clk					(clk),
		.rstn					(rst_n),
		//signal from Core_Ctrl
		.enable					(iBuffer_en),
	
		//feedback to Core_Ctrl
		.valid_pre_a				(LBUFFER_CORE_MAT_VALID_IN),
		.ready_pre_a				(CORE_LBUFFER_DATA_READY_OUT),
		.valid_pre_b				(RBUFFER_CORE_DATA_VALID_IN),
		.ready_pre_b				(CORE_RBUFFER_DATA_READY_OUT),

		.valid_nxt				(iBuffer_valid_GEMM),
		.ready_nxt				(GEMM_ready_iBuffer),

		.src_a					(LBUFFER_CORE_MAT_DATA_IN),//2k
		.src_b					(RBUFFER_CORE_DATA_DATA_IN),//1k
		.dst					(iBuffer_data_GEMM)//3k to kernel array
	);

	
	//Instance of GEMM_Core
	GEMM_Core #(
		.PE_GROUP_NUM				(4),
		.PE_LINE_NUM				(8),
		.PE_NUM					(8),
		.INT_WIDTH				(4),
		.EXP_WIDTH				(8),
		.SIG_WIDTH				(7),
		.IEEE_COMPLIANCE			(0),
		.PE_IN_WIDTH				(16),
		.PE_IN_AXU				(7),
		.PE_OUT_WIDTH				(32)
	) GEMM_Core_inst
	(
		.clk					(clk),
		.rst_n					(rst_n),
		.datatype				(datatype),

		.valid_pre				(iBuffer_valid_GEMM),
		.ready_pre				(GEMM_ready_iBuffer),
		.valid_nxt				(GEMM_valid_oBuffer),//
		.ready_nxt				(oBuffer_ready_GEMM),

		.aux_en					(aux_en),
		.src_a					(iBuffer_data_GEMM[0 +: 512]),//512b, left mat, only for test !!!!!!!!!!!!!!!!!!!!!!!!
		.src_b					(iBuffer_data_GEMM[2048 +: 1024]),//1k, right mat, only for test !!!!!!!!!!!!!!!!!!!!!!!!
		.aux					(iBuffer_data_GEMM[1024 +: 224]),//only for test !!!!!!!!!!!!!!!!!!!!!!
		.dst					(GEMM_data_oBuffer),//1k, normal result
		.mask					(mask),
		.aux_dst				(aux_dst)
	);


	
	//Instance of oBuffer
	Output_Buffer_Local #(
		.NUM					(32),
		.WIDTH					(32),
		.EXP_WIDTH				(8),
		.SIG_WIDTH				(7),
		.IEEE_COMPLIANCE			(0)
	) Output_Buffer_Local_inst
	(
		.clk					(clk),
		.rstn					(rst_n),
		.enable					(oBuffer_en),//very importance
		.aux_en					(aux_en),		

		.valid_pre				(GEMM_valid_oBuffer),
		.ready_pre				(oBuffer_ready_GEMM),//
		.valid_nxt				(oBuffer_valid_p2s),
		.ready_nxt				(p2s_ready_oBuffer),
	
		.inner_cycles				(inner_cycles),
		.right_cycles				(right_cycles),//unused
		.left_cycles				(left_cycles),//unused
		.datatype				(datatype),

		.src					(GEMM_data_oBuffer),//1k, normal src
		.aux_src				({aux_dst, 768'd0, mask}),//5k, aux src
		.dst					(oBuffer_data_p2s)//1k, as output data when aux not enabled
	);



	//assign CORE_CTR_COMPUT_DONE_OUT = kernelArray_valid_p2s;//signal for compute done

	assign CORE_QB_DATA_VALID_OUT =   output_buffer_select[0] ? output_valid : 0;
    	assign CORE_KB_DATA_VALID_OUT =   output_buffer_select[1] ? output_valid : 0;
    	assign CORE_VB_DATA_VALID_OUT =   output_buffer_select[2] ? output_valid : 0;

	wire [511:0] mid_compress;
	wire mid_valid;

	wire output_valid_cp;
	wire [511:0] data_cp;
	//core_output_valid为计算完成valid信号
	p2s p2s_inst
	(
        .clk					(clk),
        .rst_n					(rst_n),
        .clear					(CTR_CORE_COMPUT_START_IN),//core_start
        .p_data_valid				(oBuffer_valid_p2s),
        .p_data_ready				(p2s_ready_oBuffer),
        .p_data					(oBuffer_data_p2s),
        .s_data_valid				(mid_valid),
        .s_data_ready				(QB_CORE_DATA_READY_IN|KB_CORE_DATA_READY_IN|VB_CORE_DATA_READY_IN),
        .s_data					(mid_compress)
	);

	compress_top cp(
    .clk(clk),
    .rst_n(rst_n),
    .compress_start(COMPRESS_START),       // Æô¶¯ÐÅºÅ
    .input_ready(),          // ¿É½ÓÊÕÐÂÊý¾Ý
    .input_valid(mid_valid),          // ÊäÈëÊý¾ÝÓÐÐ§
    .input_data(mid_compress),           // ÊäÈëÊý¾Ý
    .output_valid(output_valid_cp),         // Êä³öÊý¾ÝÓÐÐ§
    .output_data(data_cp)           // Êä³öÊý¾Ý
);
	assign CORE_BUFFER_DATA_OUT = COMPRESS_START ? data_cp : mid_compress;
	assign output_valid = COMPRESS_START ? output_valid_cp : mid_valid;

endmodule
