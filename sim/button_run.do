# =====================================================================
# button_run.do - NUT BAM: chan -> dong bo 2 FF -> chong doi: bien dich + mo phong + song co nhan + log
# Cach dung (trong Transcript ModelSim):
#     cd {D:/.../ModelSim}        (thu muc chua cac file .v)
#     do button_run.do
# Ket qua: song tren Wave, log trong Transcript va file log_button.txt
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
foreach n {button_mmio.v tb_button.v} {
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
vsim -voptargs=+acc work.tb_button

# ---- 2. Song ----
set TB /tb_button
catch {delete wave *}
catch {radix delete PHASE}
catch {radix define PHASE {
    32'd1 "P1_reset",
    32'd2 "P2_loc_xung_nhieu",
    32'd3 "P3_nhan_tung_tang",
    32'd4 "P4_4_nut_va_reset",
    -default decimal
}}

aw -label phase -radix PHASE $TB/phase_id
aw -divider {Clock / reset}
aw -label clk $TB/clk
aw -label rst_n $TB/rst_n
aw -divider {VAO: 4 chan nut J5 (active-low, 0 = dang nhan)}
aw -label buttons -radix binary $TB/buttons
aw -divider {Sau 2 FF dong bo (active-high)}
aw -label sync0 -radix binary $TB/dut/sync0
aw -label btn_raw -radix binary $TB/btn_raw
aw -divider {RA: sau chong doi (CPU doc o 0x6000_0000)}
aw -label btn_stable -radix binary $TB/btn_stable
foreach i {0 1 2 3} {
    aw -label stable_t[expr {$i+1}] -radix binary "${TB}/btn_stable\[$i\]"
}
aw -divider {Bo dem chong doi tung nut}
foreach i {0 1 2 3} {
    aw -label cnt_t[expr {$i+1}] -radix unsigned "${TB}/dut/gen_deb\[$i\]/cnt"
}

# ---- 3. Chay + log ----
transcript file log_button.txt
echo {}
echo {================ NUT BAM: chan -> dong bo 2 FF -> chong doi ================}
echo {KICH BAN: nhan nut 1..4, kiem tra raw co truoc stable}
echo {  Phase 2: xung doi ngan bi loc, stable khong len}
echo {  Phase 3: nhan tung tang, raw len sau 2 nhip, stable len sau khi du 3 chu ky}
echo {  Phase 4: nhan 4 nut cung luc roi reset}
echo {---------- LOG tu testbench ----------}
onfinish stop
catch {run -all}
echo {---------- HET MO PHONG ----------}
transcript file {}
echo {CACH DOC SONG:}
echo {  buttons = chan vat ly (0 = nhan); btn_raw tre 2 nhip; btn_stable tre them thoi gian chong doi}
echo {  cnt_tN dem len khi raw khac stable, ve 0 khi on dinh}
catch {wave zoom full}
check_result log_button.txt {PASS tb_button}
