// Giải mã số tầng thành các đoạn LED 7 đoạn (cathode chung).
module led_7_seg_mmio (
    input  wire [2:0] current_floor,
    output reg  [6:0] seg_data
);

    // Chọn mã hiển thị theo tầng; giá trị không hợp lệ sẽ hiện chữ E.
    always @(*) begin
        case (current_floor)
            3'd0: seg_data = 7'b1000000;
            3'd1: seg_data = 7'b0000110;
            3'd2: seg_data = 7'b1011011;
            3'd3: seg_data = 7'b1001111;
            3'd4: seg_data = 7'b1100110;
            default: seg_data = 7'b1111001;
        endcase
    end
endmodule
