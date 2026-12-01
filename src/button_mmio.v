`default_nettype none

// Đổi tín hiệu nút active-low sang active-high, đồng bộ và chống dội trước khi gửi CPU.
module button_mmio #(
    parameter CLK_HZ      = 27_000_000,
    parameter DEBOUNCE_MS = 20
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [3:0] buttons,
    output reg  [3:0] btn_stable,
    output wire [3:0] btn_raw
);

localparam integer DEBOUNCE_CNT = CLK_HZ / 1000 * DEBOUNCE_MS - 1;

reg [3:0] sync0, sync1;
assign btn_raw = sync1;

// Đồng bộ tín hiệu nút với clock để giảm nguy cơ metastability.
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        sync0 <= 4'h0;
        sync1 <= 4'h0;
    end else begin
        sync0 <= ~buttons;
        sync1 <= sync0;
    end
end

genvar i;
generate
    for (i = 0; i < 4; i = i + 1) begin : gen_deb
        reg [19:0] cnt;

        // Chỉ nhận trạng thái mới khi tín hiệu ổn định đủ DEBOUNCE_CNT chu kỳ.
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) begin
                cnt           <= 20'd0;
                btn_stable[i] <= 1'b0;
            end else if (sync1[i] == btn_stable[i]) begin

                cnt <= 20'd0;
            end else if (cnt == DEBOUNCE_CNT[19:0]) begin

                btn_stable[i] <= sync1[i];
                cnt           <= 20'd0;
            end else begin

                cnt <= cnt + 1'b1;
            end
        end
    end
endgenerate

endmodule

`default_nettype wire
