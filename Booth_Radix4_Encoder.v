module booth_radix4_encoder (
    input  [7:0] multiplier,        // 8-bit multiplier
    output [11:0] booth_code_flat    // 4组*2位，低位是第0组，高位是第3组
);

    // 扩展补零
    wire [8:0] x = {multiplier, 1'b0};

    reg [1:0] code [3:0];
    integer i;

    always @(*) begin
        for (i = 0; i < 4; i = i + 1) begin
            case ({x[2*i+1], x[2*i], x[2*i-1]})
                3'b000,
                3'b111: code[i] = 3'b000;   // 0
                3'b001,
                3'b010: code[i] = 3'b001;   // +1
                3'b011: code[i] = 3'b010;   // +2
                3'b100: code[i] = 3'b110;   // -2
                3'b101,
                3'b110: code[i] = 3'b111;   // -1
                default: code[i] = 3'b000;
            endcase
        end
    end

    // 打包为一根总线：低2位是第0组，高2位是第3组
    assign booth_code_flat = {code[3], code[2], code[1], code[0]};

endmodule