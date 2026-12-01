#include <stdint.h>

#define REG32(a)    (*(volatile uint32_t *)(a))

#define UART_REG     REG32(0x40000000u)
#define LED_REG      REG32(0x50000000u)
#define BTN_REG      REG32(0x60000000u)
#define SEG_REG      REG32(0x70000000u)
#define SERVO_REG    REG32(0x80000000u)
#define STEPPER_REG  REG32(0x90000000u)
#define BUZZER_REG   REG32(0xA0000000u)
#define TIMER_REG    REG32(0xC0000000u)

#define MIN_FLOOR        1u
#define MAX_FLOOR        4u

#define MOTOR_STEPS_PER_REV        4096u
#define MOTOR_TURNS_PER_FLOOR 85u
#define MOTOR_MAX_STEPS            65535u

#if MOTOR_STEPS_PER_REV == 0 || MOTOR_TURNS_PER_FLOOR == 0
#error "Motor steps/rev and turns/floor must be greater than zero"
#endif

#define SERVO_CLOSED_ANGLE_DEG  0u
#define SERVO_OPEN_ANGLE_DEG    90u
#define SERVO_MAX_DEG       120u
#define SERVO_0_DEG_US      1000u
#define SERVO_MAX_US        2500u
#define SERVO_MOVING_BIT        (1u << 16)
#define SERVO_CURRENT_MASK      0x0fffu
#define DOOR_MOVE_TIMEOUT_MS    5000u

#define BEEP_TOTAL_MS    300u
#define DOOR_HOLD_MS     3000u
#define STEP_START_MS    50u
#define DBG_PERIOD_MS    1000u

typedef enum {
    ST_IDLE = 0,
    ST_MOVING,
    ST_BEEP,
    ST_DOOR_OPEN,
    ST_DOOR_CLOSING,
    ST_FAULT
} state_t;

static uint8_t  floor_requests[MAX_FLOOR + 1];
static uint8_t  old_buttons[MAX_FLOOR];
static state_t  state;
static uint8_t  floor;
static uint8_t  next_up;
static uint8_t  going_up;
static uint32_t state_time;
static uint32_t debug_time;
static uint8_t  motor_started;
static uint8_t  buzzer_on;
static uint8_t  door_ready;

/* Đọc bộ đếm thời gian hệ thống (đơn vị micro giây). */
static inline uint32_t micros(void) {
    return TIMER_REG;
}

/* Tính số mili giây đã trôi qua từ start_time. */
static inline uint32_t elapsed_ms(uint32_t start_time) {
    return (micros() - start_time) / 1000u;
}

/* Đổi góc cửa thành độ rộng xung servo. */
static uint32_t servo_pulse(uint16_t angle) {
    if (angle > SERVO_MAX_DEG) angle = SERVO_MAX_DEG;
    return SERVO_0_DEG_US +
           ((uint32_t)angle * (SERVO_MAX_US - SERVO_0_DEG_US) +
            SERVO_MAX_DEG / 2u) / SERVO_MAX_DEG;
}

/* Gửi góc mục tiêu tới servo cửa. */
static void set_door_angle(uint16_t angle) {
    SERVO_REG = servo_pulse(angle);
}

/* Kiểm tra servo đã dừng đúng tại góc yêu cầu chưa. */
static uint8_t door_at_angle(uint16_t angle) {
    uint32_t status = SERVO_REG;
    return ((status & SERVO_MOVING_BIT) == 0u) &&
           ((status & SERVO_CURRENT_MASK) == servo_pulse(angle));
}

/* Tính số bước động cơ cần chạy, có giới hạn để tránh tràn. */
static uint16_t floor_steps(uint32_t turns) {
    const uint32_t max_turns = (MOTOR_MAX_STEPS * 100u) / MOTOR_STEPS_PER_REV;
    if (turns > max_turns) return (uint16_t)MOTOR_MAX_STEPS;
    uint32_t steps = (turns * MOTOR_STEPS_PER_REV + 50u) / 100u;
    if (steps > MOTOR_MAX_STEPS) steps = MOTOR_MAX_STEPS;
    return (uint16_t)steps;
}

/* Khởi động động cơ theo số vòng và hướng đã chọn. */
static void start_motor(uint32_t turns, uint8_t go_up) {
    uint32_t steps = floor_steps(turns);
    if (steps != 0u) {
        if (go_up) STEPPER_REG = (steps << 2) | 0x3u;
        else       STEPPER_REG = (steps << 2) | 0x1u;
    }
}

/* Gửi một ký tự qua UART, chờ tối đa 3 ms nếu UART đang bận. */
static void send_char(char c) {
    uint32_t t = micros();
    while ((UART_REG & 1u) && ((micros() - t) < 3000u)) { }
    UART_REG = (uint32_t)(uint8_t)c;
}

/* Gửi chuỗi ký tự qua UART. */
static void send_text(const char *text) {
    while (*text) send_char(*text++);
}

/* Gửi số tầng (các tầng hiện dùng một chữ số). */
static void send_floor(uint8_t floor_num) {
    send_char((char)('0' + floor_num));
}

/* Cập nhật LED báo hướng và LED 7 đoạn hiển thị tầng. */
static void show_floor(uint8_t floor, uint8_t show_up, uint8_t show_down) {
    uint32_t led_value = (1u << (floor - 1u));
    if (show_up)   led_value |= (1u << 4);
    if (show_down) led_value |= (1u << 5);
    LED_REG = led_value;
    SEG_REG = floor;
}

/* Chỉ ghi thanh ghi khi trạng thái còi thay đổi. */
static void set_buzzer(uint8_t on) {
    if (buzzer_on != on) {
        buzzer_on = on;
        BUZZER_REG = on;
    }
}

/* Ghi nhận cạnh nhấn mới để một lần nhấn chỉ tạo một yêu cầu. */
static void read_buttons(void) {
    uint32_t button_value = BTN_REG;
    for (uint8_t index = 0; index < MAX_FLOOR; index++) {
        uint8_t button_on = 0;
        if (button_value & (1u << index)) button_on = 1;
        if (button_on && !old_buttons[index]) {
            uint8_t floor = (uint8_t)(index + 1u);
            floor_requests[floor] = 1;
            send_text("[SYS] Call registered for Floor ");
            send_floor(floor);
            send_text("\r\n");
        }
        old_buttons[index] = button_on;
    }
}

/* Chờ đủ thời gian mà vẫn tiếp tục đọc nút nhấn. */
static void wait_ms(uint32_t ms) {
    uint32_t t = micros();
    while (elapsed_ms(t) < ms) {
        read_buttons();
    }
}

/* Kiểm tra còn yêu cầu nào ở tầng phía trên không. */
static uint8_t request_above(uint8_t floor) {
    for (uint8_t floor_num = (uint8_t)(floor + 1u); floor_num <= MAX_FLOOR; floor_num++) {
        if (floor_requests[floor_num]) return 1;
    }
    return 0;
}

/* Kiểm tra còn yêu cầu nào ở tầng phía dưới không. */
static uint8_t request_below(uint8_t floor) {
    uint8_t floor_num = floor;
    while (floor_num > MIN_FLOOR) {
        floor_num--;
        if (floor_requests[floor_num]) return 1;
    }
    return 0;
}

/* Chạy động cơ một tầng và bắt đầu tính thời gian di chuyển. */
static void move_one_floor(void) {
    start_motor(MOTOR_TURNS_PER_FLOOR, going_up);
    motor_started = 0;
    state_time = micros();
}

/* Bắt đầu trạng thái phát tiếng báo đến tầng. */
static void start_beep(void) {
    state_time = micros();
    state = ST_BEEP;
    set_buzzer(1);
}

/* Ra lệnh mở cửa và chờ servo tới vị trí mở. */
static void open_door(void) {
    send_text("[SYS] Door Opening...\r\n");
    set_door_angle(SERVO_OPEN_ANGLE_DEG);
    door_ready = 0;
    state_time = micros();
    state = ST_DOOR_OPEN;
}

/* Ra lệnh đóng cửa và chờ servo về vị trí đóng. */
static void close_door(void) {
    send_text("[SYS] Door Closing...\r\n");
    set_door_angle(SERVO_CLOSED_ANGLE_DEG);
    state_time = micros();
    state = ST_DOOR_CLOSING;
}

/* Cập nhật tầng sau mỗi chặng và quyết định dừng hay đi tiếp. */
static void floor_reached(void) {
    if (going_up) floor++;
    else         floor--;

    show_floor(floor, going_up, !going_up);

    /* Dừng khi có người gọi, hết yêu cầu phía trước hoặc tới đầu tuyến. */
    uint8_t should_stop = 0;
    if (floor_requests[floor])                          should_stop = 1;
    else if (going_up  && !request_above(floor))        should_stop = 1;
    else if (!going_up && !request_below(floor))        should_stop = 1;
    if (going_up  && floor >= MAX_FLOOR)                should_stop = 1;
    if (!going_up && floor <= MIN_FLOOR)                should_stop = 1;

    if (should_stop) {
        show_floor(floor, 0, 0);
        floor_requests[floor] = 0;

        send_text("[SYS] Arrived at Floor ");
        send_floor(floor);
        send_text("!\r\n");

        start_beep();
    } else {
        send_text("[SYS] Passing Floor ");
        send_floor(floor);
        send_text("...\r\n");
        move_one_floor();
    }
}

int main(void) {
    /* Khởi tạo trạng thái và kiểm tra nhanh các thiết bị. */
    for (uint8_t index = 0; index <= MAX_FLOOR; index++) floor_requests[index] = 0;
    for (uint8_t index = 0; index < MAX_FLOOR; index++) old_buttons[index] = 0;
    state = ST_IDLE;
    floor = 1;
    next_up = 1;
    going_up = 1;
    buzzer_on = 0;
    door_ready = 0;
    motor_started = 0;

    set_door_angle(SERVO_CLOSED_ANGLE_DEG);
    SEG_REG    = 0;
    LED_REG    = 1u << (floor - 1u);
    wait_ms(200);
    LED_REG    = 0;
    wait_ms(100);
    SEG_REG    = floor;
    wait_ms(200);
    set_buzzer(1);
    wait_ms(100);
    set_buzzer(0);
    show_floor(floor, 0, 0);

    send_text("\r\n=================================\r\n");
    send_text(" ELEVATOR SYSTEM READY (FLOOR 1)\r\n");
    send_text("=================================\r\n");

    while (1) {
        read_buttons();

        switch (state) {

        case ST_IDLE:
            if (floor_requests[floor]) {
                floor_requests[floor] = 0;
                send_text("[SYS] Serving Floor ");
                send_floor(floor);
                send_text("!\r\n");
                show_floor(floor, 0, 0);
                start_beep();
                break;
            }

            {
                /* Ưu tiên tiếp tục hướng hiện tại; đổi hướng khi hết yêu cầu phía đó. */
                uint8_t should_go = 0;
                if (next_up) {
                    if (request_above(floor))      { should_go = 1; }
                    else if (request_below(floor)) { next_up = 0; should_go = 1; }
                } else {
                    if (request_below(floor))      { should_go = 1; }
                    else if (request_above(floor)) { next_up = 1; should_go = 1; }
                }

                if (should_go) {
                    going_up = next_up;
                    show_floor(floor, going_up, !going_up);
                    if (going_up) send_text("[SYS] Moving UP from Floor ");
                    else          send_text("[SYS] Moving DOWN from Floor ");
                    send_floor(floor);
                    send_text("...\r\n");

                    move_one_floor();
                    debug_time = micros();
                    state = ST_MOVING;
                }
            }
            break;

        case ST_MOVING: {
            uint32_t motor_running = STEPPER_REG & 0x01u;

            /* Chờ động cơ báo bận rồi kết thúc chặng khi đã dừng. */
            if (motor_running) {
                motor_started = 1;
                if (elapsed_ms(debug_time) >= DBG_PERIOD_MS) {
                    send_text("[DBG] Motor busy...\r\n");
                    debug_time = micros();
                }
            } else if (motor_started || elapsed_ms(state_time) >= STEP_START_MS) {
                floor_reached();
            }
            break;
        }

        case ST_BEEP: {
            uint32_t time_passed = elapsed_ms(state_time);
            /* Phát hai nhịp ngắn trong tổng thời gian báo. */
            set_buzzer((time_passed < 100u) || (time_passed >= 200u && time_passed < 300u));
            if (time_passed >= BEEP_TOTAL_MS) {
                set_buzzer(0);
                open_door();
            }
            break;
        }

        case ST_DOOR_OPEN:
            /* Chỉ bắt đầu đếm thời gian giữ cửa sau khi servo đã mở xong. */
            if (!door_ready && door_at_angle(SERVO_OPEN_ANGLE_DEG)
                               && elapsed_ms(state_time) >= 50u) {
                send_text("[SYS] Door Opened.\r\n");
                door_ready = 1;
                state_time = micros();
            }

            if (door_ready && floor_requests[floor]) {
                floor_requests[floor] = 0;
                state_time = micros();
                send_text("[SYS] Door hold extended.\r\n");
            }

            if (door_ready && elapsed_ms(state_time) >= DOOR_HOLD_MS) {
                close_door();
            }
            if (!door_ready && elapsed_ms(state_time) >= DOOR_MOVE_TIMEOUT_MS) {
                send_text("[FAULT] Door open timeout; servo target not reached.\r\n");
                state = ST_FAULT;
            }
            break;

        case ST_DOOR_CLOSING: {
            uint32_t time_passed = elapsed_ms(state_time);
            if (time_passed >= 50u && door_at_angle(SERVO_CLOSED_ANGLE_DEG)) {
                send_text("[SYS] Door Closed.\r\n");
                state = ST_IDLE;
            } else if (time_passed >= DOOR_MOVE_TIMEOUT_MS) {
                send_text("[FAULT] Door close timeout; servo target not reached.\r\n");
                state = ST_FAULT;
            }
            break;
        }

        case ST_FAULT:
            break;

        default:
            state = ST_IDLE;
            break;
        }
    }

    return 0;
}
