`default_nettype none

// CPU bật/tắt còi qua bit 0; khi bật, module tạo sóng vuông theo TONE_HZ.
module buzzer_mmio #(
    parameter CLK_HZ     = 27_000_000,
    parameter TONE_HZ    = 2000
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        data_req,
    input  wire        data_we,
    input  wire [31:0] data_wdata,
    output wire        buzzer_pin
);

localparam integer HALF_PERIOD = CLK_HZ / (TONE_HZ * 2) - 1;

reg        enable;
reg [13:0] cnt;
reg        tone;

// Lưu lệnh bật/tắt còi từ CPU.
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        enable <= 1'b0;
    else if (data_req && data_we)
        enable <= data_wdata[0];
end

// Đảo mức tín hiệu sau mỗi nửa chu kỳ để tạo âm báo.
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        cnt  <= 14'd0;
        tone <= 1'b0;
    end else if (enable) begin
        if (cnt >= HALF_PERIOD[13:0]) begin
            cnt  <= 14'd0;
            tone <= ~tone;
        end else begin
            cnt <= cnt + 1'b1;
        end
    end else begin
        cnt  <= 14'd0;
        tone <= 1'b0;
    end
end

assign buzzer_pin = enable ? tone : 1'b0;

endmodule

`default_nettype wire
