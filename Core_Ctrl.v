module Core_Ctrl
(
	input				clk,
	input 				rstn,
	input				core_start,//from p2s
	input  	[ 63 : 0 ]		cfg_data,
	input				cfg_valid,
	output reg			cfg_done,//作为ready_pre?
	
	output reg			compute_done,

	//to iBuffer
	output				iBuffer_en,
	input				data_received,
	
	//to Kernel_Array
	output				aux_en,
	output	[ 7 : 0 ] 		inner_cycles,//inner_cycle
	output	[ 7 : 0 ]		right_cycles,
	output 	[ 7 : 0 ]		left_cycles,
	output				datatype,
	output	[ 4 : 0 ]		output_buffer_select,
	
	//to oBuffer
	output				oBuffer_en,
	
	input				result_s_out
);

	reg [ 63 : 0 ] cfg_regs;
	assign aux_en = cfg_regs[34];
	assign inner_cycles = cfg_regs[ 7 : 0 ];
	assign right_cycles = cfg_regs[ 15 : 8 ];
	assign left_cycles = cfg_regs[ 23 : 16 ];
	assign datatype = cfg_regs[24];
	assign output_buffer_select = cfg_regs[ 29 : 25 ];
	wire power_test	= cfg_regs[32];
	wire end_power_test = cfg_regs[33];
	//rest bits of cfg_regs reserved
	

	//if aux is enabled, only 2048 x 3 (actually 5300+) bits data needs to be serialized out, 
	//each series (2048 bits) split into 4 x 512 bits, in total
	//transfer_number = 12
	//if aux is disenabled, follow the normal mode, transfer_number
	//depends on mat size(left cycles and right cycles)
	wire [ 17 : 0 ] TRANSFER_NUM = aux_en ? (3 * 4) : (right_cycles * left_cycles * 4);
	reg [ 17 : 0 ] cnt_s_out;
	

	//set configuration
	always@(posedge clk or negedge rstn) begin
    	if(~rstn) begin
        	cfg_regs    <=  0 ; cfg_done    <=  0 ;
    	end
    	else if(cfg_valid) begin
        	cfg_regs    <=  cfg_data ; cfg_done    <=  1'b1;
    	end
    	else begin
        	cfg_regs    <=  cfg_regs; cfg_done    <=  1'b0;
    	end
	end


	parameter 	Idle = 2'b00,
			Wait_for_result = 2'b01;
			//Wait_for_transfer = 2'b10;//only reached when aux_en = 1


	reg [ 1 : 0 ] state;
	reg [ 2 : 0 ] cnt_local;//0 -> 1 -> 2 -> 4 -> 5 -> GEMM_Core result ready -> 5 -> 5 ...
	reg data_received_r;

	always @(posedge clk or negedge rstn) begin
		if(!rstn) begin
			state <= Idle;
			cnt_s_out <= 0; compute_done <= 0;
			cnt_local <= 0; data_received_r <= 0;
		end

		else if(state == Idle) begin
			compute_done <= 0; cnt_local <= 0; cnt_s_out <= 0; data_received_r <= 0;
			if(core_start) begin//start triggered by core_start
				state <= Wait_for_result;
				cnt_s_out <= 0; cnt_local <= 0; data_received_r <= 0;
			end
		end

		else if(state == Wait_for_result) begin
			//power test temporarily unconsidered
			data_received_r <= (data_received) ? 1 : data_received_r;//must adopt continuous transfer
			cnt_local <= 	(~data_received_r) ? 0 :
					(cnt_local == 3) ? cnt_local : cnt_local + 1;

			if(result_s_out) begin//suitable for both normal mode and aux mode
                        	state <= (cnt_s_out == TRANSFER_NUM - 1) ? Idle : state;
                                cnt_s_out <= (cnt_s_out == TRANSFER_NUM - 1) ? 0 : cnt_s_out + 1;
                                compute_done <= (cnt_s_out == TRANSFER_NUM - 1) ? 1 : 0;
                       	end
		end	

		else begin
			state <= Idle; //cnt_a <= 0; cnt_b <= 0; 
			cnt_local <= 0; cnt_s_out <= 0; compute_done <= 0;
		end

	end

	assign iBuffer_en = (state == Wait_for_result);
	assign oBuffer_en = (state == Wait_for_result) & (cnt_local == 3);


endmodule
