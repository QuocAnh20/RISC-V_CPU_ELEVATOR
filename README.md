# Hệ thống SoC RISC-V trên FPGA ứng dụng điều khiển Thang Máy 4 Tầng

![Architecture](https://img.shields.io/badge/Architecture-RISC--V%20Ibex%20RV32IM-blue)
![HDL](https://img.shields.io/badge/HDL-Verilog-orange)
![FPGA](https://img.shields.io/badge/FPGA-Gowin%20Tang%20Nano%209K-green)
![Firmware](https://img.shields.io/badge/Firmware-Embedded%20C-lightgrey)

## Giới thiệu

Dự án xây dựng hệ thống **System-on-Chip (SoC)** sử dụng nhân vi xử lý **Ibex RV32IM** trên nền tảng FPGA để mô phỏng và điều khiển mô hình thang máy 4 tầng. Firmware viết bằng ngôn ngữ C giao tiếp và điều khiển trực tiếp các khối ngoại vi phần cứng thông qua cơ chế **Memory-Mapped I/O (MMIO)**.

![Kiến trúc hệ thống SoC RISC-V](images/Demo_San_Pham.png)

Phần cứng của hệ thống được thiết kế bằng **Verilog HDL** trên **Gowin EDA** (`HTS.gprj`), trong khi firmware C được biên dịch bằng toolchain RISC-V và chuyển đổi thành các file `.hex` để nạp trực tiếp vào bộ nhớ ROM/RAM trên FPGA.

---

## Chức năng chính

* **Xử lý tín hiệu gọi tầng:** Tiếp nhận yêu cầu từ 4 nút nhấn vật lý tích hợp mạch đồng bộ hóa và chống dội phím (debounce).
* **Điều khiển truyền động:** Điều khiển động cơ bước hai chiều di chuyển chính xác theo từng tầng và phục vụ các yêu cầu đang chờ trong hàng đợi.
* **Cơ chế cửa & cảnh báo:** Phát âm thanh còi báo khi đến tầng; điều khiển servo đóng/mở cửa tự động kèm cơ chế giám sát quá thời gian (timeout).
* **Hiển thị trực quan:** Cập nhật số tầng hiện tại lên LED 7 đoạn; hiển thị trạng thái tầng và chiều di chuyển qua hệ thống LED đơn.
* **Giám sát hệ thống:** Xuất bản tin log qua giao tiếp UART (khởi động, nhận yêu cầu, trạng thái di chuyển, đến tầng và cảnh báo lỗi cửa).
* **Định thời phần cứng:** Sử dụng bộ đếm Timer nội để cung cấp mốc thời gian chính xác cho firmware.

---

## Kiến trúc hệ thống

![Kiến trúc hệ thống SoC RISC-V](images/Kien_truc_RISC-V.png)

Nhân xử lý **Ibex** kết nối với bộ nhớ chung (ROM/RAM) và các khối ngoại vi thông qua bus dữ liệu. Bộ giải mã địa chỉ (Address Decoder) định tuyến các truy cập đọc/ghi của CPU tới đúng ngoại vi dựa trên bản đồ địa chỉ MMIO cố định.

---

## Phần cứng và bản đồ địa chỉ MMIO

Hệ thống được triển khai trên kit **Sipeed Tang Nano 9K** (chip FPGA **Gowin GW1NR-9C**), hoạt động ở tần số xung nhịp hệ thống **27 MHz**.

| Địa chỉ | Ngoại vi / Bộ nhớ | Truy cập | Mô tả chức năng & Thanh ghi |
| :--- | :--- | :---: | :--- |
| `0x00000000` | **RAM / ROM (16 KiB)** | R/W | Lưu trữ mã chương trình (firmware) và vùng nhớ dữ liệu thực thi của CPU. |
| `0x40000000` | **UART** | R/W | **Ghi:** Byte dữ liệu cần truyền lên máy tính.<br>**Đọc:** `Bit [0]` báo trạng thái bộ phát đang bận (`TX Busy`). |
| `0x50000000` | **LED** | W | `Bit [4]`: Báo chiều đi lên; `Bit [5]`: Báo chiều đi xuống. |
| `0x60000000` | **BUTTON** | R | Đọc trạng thái 4 nút gọi tầng đã qua mạch đồng bộ hóa và chống dội phím (debounce). |
| `0x70000000` | **LED 7 SEG** | W | Ghi mã số tầng cần hiển thị vào `Bit [2:0]`. |
| `0x80000000` | **SERVO** | R/W | **Ghi:** Độ rộng xung PWM mục tiêu (đơn vị `µs`).<br>**Đọc:** Vị trí hiện tại của servo và `Bit [16]` báo cờ đang di chuyển (`Busy`). |
| `0x90000000` | **STEPPER** | R/W | **Ghi:** Lệnh điều khiển quay (chiều quay và số bước).<br>**Đọc:** `Bit [0]` báo động cơ bước đang hoạt động (`Busy`). |
| `0xA0000000` | **BUZZER** | W | Ghi `Bit [0]` để bật (`1`) hoặc tắt (`0`) còi báo hiệu. |
| `0xC0000000` | **TIMER** | R | Đọc giá trị bộ đếm thời gian chạy tự do (free-running), độ phân giải `1 µs`. |

> **Sơ đồ chân (Pinout):** Chi tiết ánh xạ chân vật lý của FPGA được khai báo tại [`src/hts_pin.cst`](src/hts_pin.cst).

---

## Nguyên lý điều khiển

1. **Khởi tạo trạng thái đầu:** Khi cấp nguồn hoặc reset, hệ thống mặc định khởi tạo vị trí cabin ở tầng 1, cửa đóng và xóa sạch hàng đợi yêu cầu.
2. **Phát hiện và lập lịch:** Firmware phát hiện cạnh nhấn của các nút gọi tầng để xác nhận yêu cầu gọi tầng. Thuật toán điều phối ưu tiên phục vụ toàn bộ các tầng nằm trên chiều di chuyển hiện tại trước khi đảo chiều để xử lý các yêu cầu còn lại.
3. **Khi đến tầng đích:** Khi tới tầng mục tiêu, hệ thống phát **2 nhịp còi**, kích hoạt Servo mở cửa, giữ cửa mở trong 3 giây rồi tự động đóng lại.
4. **Xử lý lỗi:** Trong quá trình đóng/mở, nếu Servo không đạt tới vị trí mục tiêu trong vòng 5 giây, firmware sẽ chuyển sang trạng thái lỗi và gửi cảnh báo qua UART.

---

## Cấu trúc thư mục

```text
.
├── HTS.gprj                 # Dự án Gowin EDA
├── RISC-V/
│   ├── elevator.c           # Mã nguồn firmware điều khiển thang máy
│   ├── crt0.S               # Mã khởi động (Startup code & vector ngắt)
│   ├── link.ld              # Linker script phân vùng bộ nhớ 16 KiB
│   ├── Makefile             # Biên dịch firmware
│   └── make_hex.py          # Script tách file nhị phân thành 4 bank ROM (32-bit)
├── src/
│   ├── ibex_system_top.v    # Top-level module tích hợp nhân Ibex, RAM và ngoại vi
│   ├── *_mmio.v             # Các module ngoại vi giao tiếp chuẩn MMIO
│   ├── hts_pin.cst          # File sơ đồ chân FPGA Tang Nano 9K
│   └── firmware_bank*.hex   # File dữ liệu khởi tạo bộ nhớ ROM cho FPGA
└── sim/
    ├── tb_*.v               # Các file Testbench kiểm thử từng khối và toàn hệ thống
    └── *_run.do             # Script tự động chạy mô phỏng trên ModelSim
```

---

## Công cụ yêu cầu

* **Gowin EDA:** Dự án, tổng hợp (Synthesize), định tuyến (Place & Route) và nạp bitstream.
* **RISC-V GCC Toolchain:** Bao gồm `riscv-none-elf-gcc`, `riscv-none-elf-objcopy` và `riscv-none-elf-size`.
* **Python 3:** Chạy script `make_hex.py` để tạo các file khởi tạo bộ nhớ `.hex`.
* **ModelSim** *(tùy chọn)*: Chạy các mô phỏng dạng sóng trong thư mục `sim/`.

---

## Hướng dẫn Build & Nạp chương trình

### 1. Biên dịch Firmware
Di chuyển vào thư mục `RISC-V` và chạy lệnh `make`:

```sh
cd RISC-V
make
```

Quá trình này sẽ biên dịch `elevator.c` cùng `crt0.S`, liên kết theo `link.ld` và tự động xuất 4 file `firmware_bank*.hex` vào thư mục `src/`.

Để dọn dẹp các file trung gian (`.o`, `.elf`, `.bin`, `.hex`):

```sh
make clean
```

### 2. Tổng hợp phần cứng & Nạp FPGA
1. Mở dự án `HTS.gprj` bằng phần mềm **Gowin EDA**.
2. Kiểm tra cấu hình mã chip (`GW1NR-LV9QN88PC6/I5`) và file ràng buộc chân `.cst`.
3. Chạy **Synthesize** và **Place & Route** để tạo file bitstream (`.fs`).
4. Kết nối board **Tang Nano 9K** qua cáp USB-C và nạp bitstream vào FPGA bằng **Gowin Programmer**.

---

## Mô phỏng trên ModelSim

Các phần mô phỏng nằm trong thư mục `sim/`. Thiết lập thư mục làm việc của ModelSim tại thư mục gốc chứa cả `src/` (để nạp được các file `firmware_bank*.hex`).

* **Mô phỏng từng ngoại vi độc lập** (ví dụ khối điều khiển động cơ bước):
  ```tcl
  do sim/stepper_run.do
  ```

* **Mô phỏng toàn hệ thống SoC:** Cần trỏ biến `IBEX_DIR` tới thư mục chứa mã nguồn RTL của nhân Ibex trước khi chạy script:
  ```tcl
  set IBEX_DIR {D:/path/to/ibex/rtl}
  do sim/top_run.do
  ```

---

## Kết nối phần cứng & Vận hành

1. **Nạp cấu hình:** Nạp bitstream đã tổng hợp lên board Tang Nano 9K.
2. **Cấp nguồn:** Cấp nguồn riêng phù hợp cho động cơ bước Stepper Motor và động cơ Servo; đảm bảo **nối chung Mass (GND)** giữa nguồn ngoài và board FPGA.
