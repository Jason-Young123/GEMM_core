//流水寄存器

module register #(
    parameter NUM = 8*8*8,
    parameter WIDTH = 8
)
(
    input                   clk     ,
    input                   rstn        ,
    //valid-ready protocol
    input                   valid_pre   ,
    output                  ready_pre   ,
    output                  valid_nxt   ,
    input                   ready_nxt   ,
    //data
    input [ NUM * WIDTH - 1 : 0 ]     src     ,
    output [ NUM * WIDTH - 1 : 0 ]    dst
);

    wire [NUM * WIDTH - 1 : 0] src_w;
    assign src_w = src;

	//寄存器
    reg [ NUM * WIDTH - 1 : 0 ] dst_r;
    always@(posedge clk or negedge rstn) begin
        if(!rstn) begin
            dst_r <= { NUM * WIDTH {1'b0}};
        end
        else if(valid_pre & ready_pre) begin
            dst_r <= src_w;
        end
        else begin
            dst_r <= dst_r;
        end
    end
    assign dst = dst_r;


	//输出逻辑
	reg valid_nxt_r;
    always@(posedge clk or negedge rstn) begin
        if(!rstn) begin
            valid_nxt_r <= 1'b0;
        end
        else if(valid_pre) begin
            valid_nxt_r <= 1'b1;
        end
        else if(ready_nxt) begin
            valid_nxt_r <= 1'b0;
        end
        else begin
            valid_nxt_r <= valid_nxt_r;
        end
    end

    assign valid_nxt = valid_nxt_r;
    assign ready_pre = (~valid_nxt) || ready_nxt;


endmodule
