# =====================================================================
# led7seg_run.do - LED 7 DOAN: bien dich + mo phong + song co nhan + log
# Cach dung (trong Transcript ModelSim):
#     cd {D:/.../HTS_N12_11_5}        (hoac thu muc ModelSim, hoac thu muc chua file .v)
#     do led7seg_run.do
# Tu tim led_7_seg_mmio.v va tb_led7seg.v trong: thu muc hien tai, src/, sim/, ModelSim/
# Ket qua: song tren Wave, log trong Transcript va file log_led7seg.txt
# =====================================================================

proc findf {name} {
    foreach d {. src sim ModelSim} {
        set p [file join $d $name]
        if {[file exists $p]} { return $p }
    }
    return ""
}

set DUT_FILE [findf led_7_seg_mmio.v]
set TB_FILE  [findf tb_led7seg.v]
if {$DUT_FILE eq "" || $TB_FILE eq ""} {
    echo {!! Khong tim thay led_7_seg_mmio.v hoac tb_led7seg.v. Hay cd vao thu muc project roi chay lai.}
    return
}

# ---- 1. Bien dich + mo phong ----
catch {quit -sim}
if {![file isdirectory work]} { vlib work }
vlog -sv -work work $DUT_FILE $TB_FILE
vsim -voptargs=+acc work.tb_led7seg

# ---- 2. Song ----
set TB /tb_led7seg
catch {delete wave *}

catch {radix delete PHASE}
catch {radix define PHASE {
    32'd1 "P1_ma_0_1",
    32'd2 "P2_ma_2_4",
    32'd3 "P3_ma_5_7_E",
    -default decimal
}}
catch {radix delete SEG7}
catch {radix define SEG7 {
    7'b1000000 "dash",
    7'b0000110 "1",
    7'b1011011 "2",
    7'b1001111 "3",
    7'b1100110 "4",
    7'b1111001 "E",
    -default binary
}}

add wave -label phase -radix PHASE $TB/phase_id
add wave -divider {VAO: ma tang CPU ghi vao 0x7000_0000}
add wave -label current_floor -radix unsigned $TB/current_floor
add wave -divider {RA: 7 doan gfedcba (common-cathode, 1 = sang)}
add wave -label seg_chu -radix SEG7 $TB/seg_data
add wave -label seg_bit -radix binary $TB/seg_data
# Tung doan rieng le (bit select) - neu ModelSim khong nhan thi bo qua
foreach {lbl idx} {g 6 f 5 e 4 d 3 c 2 b 1 a 0} {
    set p "${TB}/seg_data\[$idx\]"
    catch {add wave -label $lbl -radix binary $p}
}

# ---- 3. Chay + log ----
transcript file log_led7seg.txt
echo {}
echo {================ LED 7 DOAN: ma tang -> gfedcba ================}
echo {KICH BAN: moi 1 ns testbench doi current_floor, kiem tra seg_data}
echo {  Phase 1: ma 0 -> dau gach (-), ma 1 -> so 1}
echo {  Phase 2: ma 2,3,4 -> so 2,3,4}
echo {  Phase 3: ma 5,6,7 khong hop le -> chu E}
echo {---------- LOG tu testbench (PASS = dat, Fatal = loi) ----------}
onfinish stop
run -all
echo {---------- HET MO PHONG ----------}

# ---- 4. Bang ket qua doc tu waveform (do giua moi buoc 1 ns) ----
echo {BANG KET QUA TREN SONG:}
echo {  tang   seg_data(gfedcba)   hien thi}
set names {- 1 2 3 4 E E E}
for {set i 0} {$i < 8} {incr i} {
    set t [expr {$i * 1000 + 500}]
    if {[catch {examine -time ${t}ps -radix binary $TB/seg_data} v]} { set v "?" }
    echo "   $i      $v              [lindex $names $i]"
}
echo {CACH DOC SONG:}
echo {  Mach to hop, khong co clock: seg_data doi ngay khi current_floor doi}
echo {  seg_chu hien ky tu; seg_bit hien 7 bit; a..g la tung doan (1 = sang)}
echo {  Mo phong chi khoang 8 ns nen zoom full la thay het}
echo {Log da luu: log_led7seg.txt}
transcript file {}
wave zoom full
