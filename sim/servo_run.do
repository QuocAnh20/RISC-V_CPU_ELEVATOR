# =====================================================================
# servo_run.do - SERVO cua: PWM 50 Hz, nhich 10 us/khung: bien dich + mo phong + song co nhan + log
# Cach dung (trong Transcript ModelSim):
#     cd {D:/.../ModelSim}        (thu muc chua cac file .v)
#     do servo_run.do
# Ket qua: song tren Wave, log trong Transcript va file log_servo.txt
# =====================================================================

proc findf {name} {
    foreach d {. src sim ModelSim} {
        set p [file join $d $name]
        if {[file exists $p]} { return $p }
    }
    return ""
}

# them 1 tin hieu vao Wave, loi thi bo qua (khong lam dung script)
proc aw {args} {
    if {[catch {add wave {*}$args} e]} { echo "  (bo qua tin hieu: $e)" }
}

# doc file log, bao DAT / LOI
proc check_result {logf token} {
    if {[catch {set fh [open $logf r]; set txt [read $fh]; close $fh}]} {
        echo "?? Khong doc duoc $logf"
        return
    }
    set okp [expr {[string first $token $txt] >= 0}]
    set bad [regexp {\*\* (Fatal|Error)} $txt]
    if {$okp && !$bad} {
        echo "==== KET QUA: DAT ($token) ===="
    } else {
        echo "==== KET QUA: LOI - xem dong Fatal/Error trong Transcript ===="
    }
}

set FILES {}
foreach n {servo_mmio.v tb_servo.v} {
    set p [findf $n]
    if {$p eq ""} {
        echo "!! Khong tim thay $n. Hay cd vao thu muc project roi chay lai."
        return
    }
    lappend FILES $p
}

# ---- 1. Bien dich + mo phong ----
catch {quit -sim}
if {![file isdirectory work]} { vlib work }
vlog -sv -work work {*}$FILES
vsim -voptargs=+acc work.tb_servo

# ---- 2. Song ----
set TB /tb_servo
catch {delete wave *}
catch {radix delete PHASE}
catch {radix define PHASE {
    32'd1 "P1_reset_cua_dong_1000us",
    32'd2 "P2_ghi_2125us_busy",
    32'd3 "P3_nhich_10us_moi_khung",
    32'd4 "P4_ghi_1000us_dong_cua",
    32'd5 "P5_gioi_han_va_reset",
    -default decimal
}}

# KHONG add clk/frame_cnt (1 MHz chay ~4.6 s se lam file wlf rat nang)
aw -label phase -radix PHASE $TB/phase_id
aw -label rst_n $TB/rst_n
aw -divider {VAO: CPU ghi/doc 0x8000_0000}
aw -label data_req $TB/data_req
aw -label data_we $TB/data_we
aw -label data_wdata -radix unsigned $TB/data_wdata
aw -label data_rdata -radix hex $TB/data_rdata
aw -divider {Muc tieu / vi tri hien tai (us)}
aw -label target_us -radix unsigned $TB/dut/target_us
aw -label cur_us -radix unsigned $TB/dut/cur_us
aw -label cur_us_analog -format analog-step -height 80 -min 500 -max 2500 -radix unsigned $TB/dut/cur_us
aw -label ramp_changes -radix unsigned $TB/ramp_changes
aw -divider {RA: xung PWM servo}
aw -label servo_pin $TB/servo_pin

# ---- 3. Chay + log ----
transcript file log_servo.txt
echo {}
echo {================ SERVO cua: PWM 50 Hz, nhich 10 us/khung ================}
echo {KICH BAN: mo cua 1000 -> 2125 us roi dong lai, moi khung 20 ms nhich toi da 10 us}
echo {  Mo phong khoang 4.6 giay (1 MHz) nen co the mat vai chuc giay, cho den khi co dong KET QUA}
echo {---------- LOG tu testbench ----------}
onfinish stop
catch {run -all}
echo {---------- HET MO PHONG ----------}
transcript file {}
echo {CACH DOC SONG:}
echo {  cur_us_analog la duong doc nghieng len/xuong (rampa 1000 <-> 2125)}
echo {  Muon thay xung PWM: wave zoom range 2000ms 2100ms (cua dang mo, rong xung 2125 us)}
echo {  Muon thay dong/mo: ramp_changes cuoi cung = 226}
catch {wave zoom full}
check_result log_servo.txt {PASS tb_servo}
