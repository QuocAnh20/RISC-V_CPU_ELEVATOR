# =====================================================================
# stepper_run.do - STEPPER: 8 pha nua buoc, 2 chieu: bien dich + mo phong + song co nhan + log
# Cach dung (trong Transcript ModelSim):
#     cd {D:/.../ModelSim}        (thu muc chua cac file .v)
#     do stepper_run.do
# Ket qua: song tren Wave, log trong Transcript va file log_stepper.txt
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
foreach n {stepper_mmio.v tb_motor.v} {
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
vsim -voptargs=+acc work.tb_motor

# ---- 2. Song ----
set TB /tb_motor
catch {delete wave *}
catch {radix delete PHASE}
catch {radix define PHASE {
    32'd1 "P1_reset",
    32'd2 "P2_chieu_LEN_8_buoc",
    32'd3 "P3_chieu_XUONG_8_buoc",
    32'd4 "P4_lenh_0_buoc",
    32'd5 "P5_reset_giua_hanh_trinh",
    -default decimal
}}

aw -label phase -radix PHASE $TB/phase_id
aw -divider {Clock / reset}
aw -label clk $TB/clk
aw -label rst_n $TB/rst_n
aw -divider {VAO: lenh CPU ghi 0x9000_0000 (bit0=start bit1=dir bit[17:2]=so buoc)}
aw -label data_req $TB/data_req
aw -label data_we $TB/data_we
aw -label data_wdata -radix hex $TB/data_wdata
aw -label data_rdata -radix hex $TB/data_rdata
aw -divider {Ben trong}
aw -label busy $TB/dut/busy
aw -label dir $TB/dut/dir
aw -label steps_remain -radix unsigned $TB/dut/steps_remain
aw -label clk_cnt -radix unsigned $TB/dut/clk_cnt
aw -label phase_idx -radix unsigned $TB/dut/phase
aw -divider {RA: 4 chan cuon day}
aw -label motor_pins -radix binary $TB/motor_pins
foreach {lbl idx} {bit3 3 bit2 2 bit1 1 bit0 0} {
    aw -label $lbl -radix binary "${TB}/motor_pins\[$idx\]"
}
aw -divider {Theo doi cua testbench}
aw -label changes -radix unsigned $TB/changes
aw -label direction_check -radix unsigned $TB/direction_check

# ---- 3. Chay + log ----
transcript file log_stepper.txt
echo {}
echo {================ STEPPER: 8 pha nua buoc, 2 chieu ================}
echo {KICH BAN: chay 8 buoc moi chieu, kiem tra thu tu pha}
echo {  Phase 2: LEN 8 buoc (dir=1)  Phase 3: XUONG 8 buoc (dir=0)}
echo {  Phase 4: lenh 0 buoc, motor khong chay}
echo {  Phase 5: reset giua hanh trinh, 4 pha ve 0}
echo {---------- LOG tu testbench ----------}
onfinish stop
catch {run -all}
echo {---------- HET MO PHONG ----------}
transcript file {}
echo {CACH DOC SONG:}
echo {  busy len 1 sau lenh start, steps_remain giam 8 -> 0, motor_pins doi 1 pha moi 10 clock}
echo {  Het buoc: busy=0 va motor_pins=0000}
catch {wave zoom full}
check_result log_stepper.txt {PASS tb_motor}
