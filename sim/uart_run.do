# ModelSim: waveform UART (chay: do uart_run.do)
# Sua danh sach file RTL cho dung may cua ban (uart_mmio.v ...)

quit -sim
if {![file exists work]} { vlib work }
vlog -sv tb_uart.v uart_mmio.v
vsim -voptargs=+acc work.tb_uart

set TB /tb_uart
catch {delete wave *}

# ham them tin hieu an toan: sai ten chi canh bao, khong dung macro
proc aw {label path args} {
    if {[catch {eval add wave -label $label $args $path} err]} {
        echo "!! BO QUA $label : $path khong ton tai"
    }
}

radix define UART_TX {
    4'd0  "IDLE",  4'd1  "STOP",  4'd2 "D7", 4'd3 "D6", 4'd4 "D5",
    4'd5  "D4",    4'd6  "D3",    4'd7 "D2", 4'd8 "D1", 4'd9 "D0",
    4'd10 "START",
    -default hexadecimal
}

aw clk       $TB/clk
aw resetn    $TB/resetn
aw phase     $TB/phase_id -radix unsigned

add wave -divider "UART TX (CPU -> PC)"
aw enable_w  $TB/reg_dat_we
aw data_in   $TB/reg_dat_di -radix hexadecimal
aw ser_tx    $TB/ser_tx
aw tx_bitcnt $TB/dut/send_bitcnt -radix UART_TX
aw tx_busy   $TB/reg_tx_busy

add wave -divider "UART RX (PC -> CPU)"
aw ser_rx    $TB/ser_rx
aw rx_state  $TB/dut/recv_state -radix unsigned
aw rx_valid  $TB/dut/recv_buf_valid
aw rx_buf    $TB/dut/recv_buf_data -radix hexadecimal
aw read_en   $TB/reg_dat_re
aw data_out  $TB/reg_dat_do -radix hexadecimal

# testbench ket thuc bang $finish (~400 us), TIMEOUT 1 ms
run -all
wave zoom full
