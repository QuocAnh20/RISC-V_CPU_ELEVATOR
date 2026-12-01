# =====================================================================
# buzzer_run.do - BUZZER 2 kHz tai 27 MHz: bien dich + mo phong + song co nhan + log
# Cach dung (trong Transcript ModelSim):
#     cd {D:/.../ModelSim}        (thu muc chua cac file .v)
#     do buzzer_run.do
# Ket qua: song tren Wave, log trong Transcript va file log_buzzer.txt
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
foreach n {buzzer_mmio.v tb_buzzer.v} {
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
vsim -voptargs=+acc work.tb_buzzer

# ---- 2. Song ----
set TB /tb_buzzer
catch {delete wave *}
catch {radix delete PHASE}
catch {radix define PHASE {
    32'd1 "P1_bat_tone_2kHz",
    32'd2 "P2_tat_buzzer",
    32'd3 "P3_reset_khi_dang_phat",
    -default decimal
}}

aw -label phase -radix PHASE $TB/phase_id
aw -divider {Clock / reset (27 MHz)}
aw -label clk $TB/clk
aw -label rst_n $TB/rst_n
aw -divider {VAO: CPU ghi 0xA000_0000 (bit0 = bat/tat)}
aw -label data_req $TB/data_req
aw -label data_we $TB/data_we
aw -label data_wdata -radix hex $TB/data_wdata
aw -divider {Ben trong}
aw -label enable $TB/dut/enable
aw -label cnt -radix unsigned $TB/dut/cnt
aw -label tone $TB/dut/tone
aw -divider {RA: chan buzzer}
aw -label buzzer_pin $TB/buzzer_pin

# ---- 3. Chay + log ----
transcript file log_buzzer.txt
echo {}
echo {================ BUZZER 2 kHz tai 27 MHz ================}
echo {KICH BAN: bat/tat buzzer qua MMIO, do chu ky tone}
echo {  Phase 1: bit0=1 -> song vuong 2 kHz (chu ky 500 us, muc cao 250 us)}
echo {  Phase 2: bit0=0 -> chan ve 0}
echo {  Phase 3: reset khi dang phat -> chan ve 0}
echo {---------- LOG tu testbench ----------}
onfinish stop
catch {run -all}
echo {---------- HET MO PHONG ----------}
transcript file {}
echo {CACH DOC SONG:}
echo {  Dung cursor do khoang giua 2 suon len cua buzzer_pin = 500 us}
echo {  Zoom full roi keo vung quanh 0.2 ms-1.2 ms de thay ro tung xung}
catch {wave zoom full}
check_result log_buzzer.txt {PASS tb_buzzer}
