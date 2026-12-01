# =====================================================================
# top_run.do - TOP MODULE ibex_system_top (CPU Ibex + tat ca ngoai vi)
# Cach dung (trong Transcript ModelSim):
#     cd {D:/.../ModelSim}              (thu muc co cac file .v VA thu muc src/ chua firmware_bank0..3.hex)
#     set IBEX_DIR {D:/.../ibex/rtl}    (thu muc RTL cua Ibex, can ibex_top.sv ben trong)
#     do top_run.do
# Doi testbench (mac dinh tb_ibex_system_top):
#     set TB_NAME tb_led        ;# hoac tb_power_on
# Neu co san danh sach file Ibex theo dung thu tu bien dich, dat vao file
#     ibex_files.f  (moi dong 1 file hoac +incdir+...) thi script dung file do.
# Ket qua: song tren Wave, log trong Transcript va file log_top.txt
# =====================================================================

if {![info exists TB_NAME]} { set TB_NAME tb_ibex_system_top }
if {![info exists IBEX_DIR]} {
    set IBEX_DIR ""
    if {[file exists src/ibex_top.v] || [file exists src/ibex_top.sv]} { set IBEX_DIR src }
}
if {![info exists VLOG_DEFS]} { set VLOG_DEFS "" }   ;# vi du: set VLOG_DEFS {+define+SYNTHESIS}

proc findf {name} {
    foreach d {. src sim ModelSim} {
        set p [file join $d $name]
        if {[file exists $p]} { return $p }
    }
    return ""
}
proc aw {args} {
    if {[catch {add wave {*}$args} e]} { echo "  (bo qua tin hieu: $e)" }
}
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
# de quy lay file .sv/.v trong thu muc
proc rglob {dir} {
    set r {}
    foreach f [glob -nocomplain -directory $dir *.sv *.v] { lappend r $f }
    foreach d [glob -nocomplain -types d -directory $dir *] { set r [concat $r [rglob $d]] }
    return $r
}
# thu tu: package truoc, roi den cac module
proc prio {f} {
    set n [file tail $f]
    if {[string match prim_*_pkg.* $n]} { return 0 }
    if {[string match ibex_pkg.* $n]}   { return 1 }
    if {[string match *_pkg.* $n]}      { return 2 }
    return 3
}

# ---- 0. Firmware hex: ibex_system_top doc bang $readmemh "src/firmware_bankN.hex" ----
# Neu hex nam ngay trong thu muc hien tai thi tu copy vao src/
foreach b {0 1 2 3} {
    if {![file exists src/firmware_bank$b.hex] && [file exists firmware_bank$b.hex]} {
        file mkdir src
        file copy -force firmware_bank$b.hex src/firmware_bank$b.hex
        echo "  da copy firmware_bank$b.hex -> src/"
    }
    if {![file exists src/firmware_bank$b.hex]} {
        echo "!! Thieu firmware_bank$b.hex (can trong [pwd]/src). CPU se chay lenh X."
    }
}

# ---- 1. File ngoai vi + top + tb ----
set MY {}
foreach n {led_7_seg_mmio.v button_mmio.v uart_mmio.v stepper_mmio.v buzzer_mmio.v servo_mmio.v ibex_system_top.v} {
    set p [findf $n]
    if {$p eq ""} { echo "!! Khong tim thay $n"; return }
    lappend MY $p
}
set TBF [findf $TB_NAME.v]
if {$TBF eq ""} { echo "!! Khong tim thay $TB_NAME.v"; return }

# ---- 2. RTL cua Ibex ----
set IBEX_ARGS {}
if {[file exists ibex_files.f]} {
    set IBEX_ARGS [list -f ibex_files.f]
} elseif {$IBEX_DIR ne "" && [file isdirectory $IBEX_DIR]} {
    set all [rglob $IBEX_DIR]
    set keep {}
    foreach f $all {
        set n [file tail $f]
        if {[string match *tracer* $n] || [string match *tracing* $n]} { continue }
        if {[string match prim_assert*.sv $n]} { continue }     ;# chi la file include
        if {[string match *_tb.* $n] || [string match tb_* $n]} { continue }
        if {[lsearch -exact {led_7_seg_mmio.v button_mmio.v uart_mmio.v stepper_mmio.v buzzer_mmio.v servo_mmio.v ibex_system_top.v} $n] >= 0} { continue }
        lappend keep $f
    }
    set sorted [lsort -command {apply {{a b} {
        set pa [prio $a]; set pb [prio $b]
        if {$pa != $pb} { return [expr {$pa < $pb ? -1 : 1}] }
        return [string compare $a $b]
    }}} $keep]
    set dirs {}
    foreach f $all { lappend dirs [file dirname $f] }
    foreach d [lsort -unique $dirs] { lappend IBEX_ARGS +incdir+$d }
    set IBEX_ARGS [concat $IBEX_ARGS $sorted]
} else {
    echo "!! Chua co RTL Ibex. Hay: set IBEX_DIR {duong/dan/ibex/rtl}  roi  do top_run.do"
    echo "!! (hoac tao ibex_files.f chua danh sach file Ibex theo thu tu bien dich)"
    return
}

# ---- 3. Bien dich + mo phong ----
catch {quit -sim}
if {![file isdirectory work]} { vlib work }
vlog -sv -work work {*}$VLOG_DEFS {*}$IBEX_ARGS {*}$MY $TBF
vsim -voptargs=+acc work.$TB_NAME

# ---- 4. Song ----
set TB /$TB_NAME
catch {delete wave *}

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

aw -label phase -radix unsigned $TB/phase_id
aw -divider {Clock / reset}
aw -label clk $TB/clk
aw -label rst_n $TB/rst_n
aw -label rst_ni $TB/dut/rst_ni
aw -divider {VAO NGOAI: 4 nut (0 = nhan), UART RX}
aw -label buttons -radix binary $TB/buttons
aw -label btn_raw -radix binary $TB/dut/btn_raw
aw -label btn_stable -radix binary $TB/dut/btn_stable
aw -label uart_rx $TB/uart_rx
aw -divider {CPU: lay lenh}
aw -label instr_req $TB/dut/instr_req
aw -label instr_addr -radix hex $TB/dut/instr_addr
aw -label instr_rdata -radix hex $TB/dut/instr_rdata
aw -divider {CPU: bus du lieu / MMIO}
aw -label data_req $TB/dut/data_req
aw -label data_we $TB/dut/data_we
aw -label data_addr -radix hex $TB/dut/data_addr
aw -label data_wdata -radix hex $TB/dut/data_wdata
aw -label data_rdata -radix hex $TB/dut/data_rdata
aw -divider {Giai ma dia chi (1 = dang chon)}
aw -label uart_sel $TB/dut/uart_sel
aw -label led_sel $TB/dut/led_sel
aw -label button_sel $TB/dut/button_sel
aw -label seg_sel $TB/dut/seg_sel
aw -label servo_sel $TB/dut/servo_sel
aw -label stepper_sel $TB/dut/stepper_sel
aw -label buzzer_sel $TB/dut/buzzer_sel
aw -label timer_sel $TB/dut/timer_sel
aw -divider {RA: LED 7 doan (0x7000_0000)}
aw -label seg_floor_reg -radix unsigned $TB/dut/seg_floor_reg
aw -label seg_chu -radix SEG7 $TB/seg_data
aw -label seg_bit -radix binary $TB/seg_data
aw -divider {RA: LED huong (0x5000_0000)}
aw -label led_reg -radix binary $TB/dut/led_reg
aw -label led_up $TB/led_up
aw -label led_down $TB/led_down
aw -divider {RA: Stepper (0x9000_0000)}
aw -label stepper_busy $TB/dut/u_stepper/busy
aw -label steps_remain -radix unsigned $TB/dut/u_stepper/steps_remain
aw -label motor_pins -radix binary $TB/motor_pins
aw -divider {RA: Servo cua (0x8000_0000)}
aw -label servo_target_us -radix unsigned $TB/dut/u_servo/target_us
aw -label servo_cur_us -radix unsigned $TB/dut/u_servo/cur_us
aw -label servo_cur_analog -format analog-step -height 70 -min 500 -max 2500 -radix unsigned $TB/dut/u_servo/cur_us
aw -label servo_pin $TB/servo_pin
aw -divider {RA: Buzzer (0xA000_0000)}
aw -label buzzer_pin $TB/buzzer_pin
aw -divider {RA: UART TX (0x4000_0000)}
aw -label uart_tx $TB/uart_tx
aw -label uart_tx_busy $TB/dut/uart_tx_busy
aw -divider {Timer us (0xC000_0000)}
aw -label timer_us -radix unsigned $TB/dut/timer_us
aw -divider {Dem cua testbench tb_ibex_system_top (tb khac se bi bo qua)}
aw -label sim_us -radix unsigned $TB/sim_us
aw -label arrival_count -radix unsigned $TB/arrival_count
aw -label completed_legs -radix unsigned $TB/completed_legs
aw -label opened_count -radix unsigned $TB/opened_count
aw -label closed_count -radix unsigned $TB/closed_count

# ---- 5. Chay + log ----
transcript file log_top.txt
echo {}
echo "================ TOP MODULE: Ibex + ngoai vi ($TB_NAME) ================"
echo {tb_ibex_system_top: reset -> boot 0x80 -> goi tang 4 roi xep tang 2,3 -> goi tang 1 -> reset}
echo {tb_led            : CPU ghi MMIO LED/servo bang force}
echo {tb_power_on       : cap nguon khong bam reset, POR tu khoi dong}
echo {---------- LOG tu testbench ----------}
onfinish stop
catch {run -all}
echo {---------- HET MO PHONG ----------}
transcript file {}
echo {CACH DOC SONG:}
echo {  data_req/data_addr/data_wdata: moi lan CPU ghi/doc ngoai vi}
echo {  Dia chi 0x5=LED 0x6=nut 0x7=LED7SEG 0x8=servo 0x9=stepper 0xA=buzzer 0xC=timer 0x4=UART}
echo {  Neu mo phong dung vi Fatal, xem Transcript de biet o phase nao}
catch {wave zoom full}
check_result log_top.txt "PASS $TB_NAME"
