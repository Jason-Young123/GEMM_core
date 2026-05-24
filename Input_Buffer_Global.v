module Input_Buffer_Global #(
        parameter NUM = 64,
        parameter WIDTH = 16
)

(
    input                   clk         ,
    input                   rstn            ,
    input					enable,
	//valid-ready protocol
    input                   valid_pre_a   ,
    output                  ready_pre_a  ,
    input                   valid_pre_b   ,
    output                  ready_pre_b   ,

	//2 to 1
	output 					valid_nxt,
	input					ready_nxt,
    
	//data transfer
    //src_a,2k, 1 cycle to transfer
    input [ NUM * WIDTH * 2 - 1 : 0 ]     	src_a,//data, 2k, {aux, 512'b0, 512'b lmat}
    //src_b,1k, 1 cycle to transfer
    input [ NUM * WIDTH - 1 : 0 ]     		src_b,//weight, 1k = 8*8*16
    output [ NUM * WIDTH * 3 - 1 : 0 ]    	dst//3k, { src_b, src_a }
);
	
	reg [ NUM * WIDTH * 2 - 1 : 0 ] src_a_r;//2k
	reg [ NUM * WIDTH - 1 : 0 ] src_b_r;//1k
	assign dst = {src_b_r, src_a_r};//3k


	//synchronize the receiving of src_a and src_b
	
	//寄存器src_a_r
    always@(posedge clk or negedge rstn) begin
        if(!rstn) begin
            src_a_r <= { NUM * WIDTH * 2 {1'b0}};
        end
		//else if(~enable) begin
		//	src_a_r <= 0;
		//end
        else if(valid_pre_a & ready_pre_a) begin
            src_a_r <= src_a;
        end
        else begin
            src_a_r <= src_a_r;
        end
    end

	//寄存器src_b_r
    always@(posedge clk or negedge rstn) begin
        if(!rstn) begin
            src_b_r <= { NUM * WIDTH {1'b0}};
        end
		//else if(~enable) begin
		//	src_b_r <= 0;
		//end
        else if(valid_pre_b & ready_pre_b) begin
            src_b_r <= src_b;
        end
        else begin
            src_b_r <= src_b_r;
        end
    end



    //输出逻辑
    reg [ 1 : 0 ] valid_nxt_r;
    always@(posedge clk or negedge rstn) begin
        if(!rstn) begin
            valid_nxt_r <= 2'b00;
        end
		//else if(~enable) begin
		//	valid_nxt_r <= 2'b00;
		//end
        else if(valid_pre_a & valid_pre_b & enable) begin//synchronous
            valid_nxt_r <= 2'b11;
        end
		else if(valid_pre_a & enable) begin//only a
			valid_nxt_r[0] <= 1'b1;
		end
		else if(valid_pre_b & enable) begin//only b
			valid_nxt_r[1] <= 1'b1;
		end
		//enable只影响向前接收数据,不影响向后级传输数据
        else if(ready_nxt & &valid_nxt_r) begin
            valid_nxt_r <= 2'b00;
        end
        else begin
            valid_nxt_r <= valid_nxt_r;
        end
    end

    assign valid_nxt = &valid_nxt_r;
   	assign ready_pre_a = (~valid_nxt_r[0] || ready_nxt) & enable;
	assign ready_pre_b = (~valid_nxt_r[1] || ready_nxt) & enable;
   	//assign ready_pre = (~valid_nxt) || ready_nxt;
	

endmodule




