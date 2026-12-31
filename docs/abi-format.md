# ABI Format Specification

SPI communication protocol between RP2040 MCU and FPGA.

## SPI Frame (16 bits)

```
Bit 15: R/W̅ (must be 0 for write)
Bits 14-10: Address (0x00-0x1F)
Bits 9-0: Data (10-bit value)
```

All registers are write-only. No read operations supported.

### Timing Diagram

#### Write Transaction

```
CS̅   ────┐                                                      ┌────
         └──────────────────────────────────────────────────────┘

SCK  ────────┐   ┐   ┐   ┐   ┐   ┐   ┐   ┐   ┐   ┐   ┐   ┐   ┐
             └─┐ └─┐ └─┐ └─┐ └─┐ └─┐ └─┐ └─┐ └─┐ └─┐ └─┐ └─┐ └─

MOSI ────────┤ 0 │A4 │A3 │A2 │A1 │A0 │D9 │D8 │...│D1 │D0 │───
             └───┴───┴───┴───┴───┴───┴───┴───┴───┴───┴───
              R/W̅  ├────Address────┤  ├────────Data────────┤
```

**Transaction Sequence:**

1. MCU asserts CS̅ (Chip Select) LOW
2. MCU clocks out 16 bits on MOSI:
   - Bit 15: R/W̅ flag (0 for write)
   - Bits 14-10: 5-bit register address
   - Bits 9-0: 10-bit data value
3. MCU de-asserts CS̅ HIGH
4. FPGA latches data on CS̅ rising edge

### Timing Requirements

| Parameter | Min | Typ | Max | Unit | Notes |
|-----------|-----|-----|-----|------|-------|
| SPI Clock Frequency | 100 | 1000 | 10000 | kHz | |
| CS̅ Setup Time | 10 | - | - | ns | Before first clock edge |
| CS̅ Hold Time | 10 | - | - | ns | After last clock edge |
| Inter-transaction Gap | 100 | - | - | ns | CS̅ high between transactions |

## Register Map

### Control Registers

| Address | Bit Range | Field Name | Type | Description |
|---------|-----------|------------|------|-------------|
| 0x00 | [9:0] | `rotary_potentiometer_1` | W | Rotary potentiometer 1 value (0-1023) |
| 0x01 | [9:0] | `rotary_potentiometer_2` | W | Rotary potentiometer 2 value (0-1023) |
| 0x02 | [9:0] | `rotary_potentiometer_3` | W | Rotary potentiometer 3 value (0-1023) |
| 0x03 | [9:0] | `rotary_potentiometer_4` | W | Rotary potentiometer 4 value (0-1023) |
| 0x04 | [9:0] | `rotary_potentiometer_5` | W | Rotary potentiometer 5 value (0-1023) |
| 0x05 | [9:0] | `rotary_potentiometer_6` | W | Rotary potentiometer 6 value (0-1023) |
| 0x06 | [0] | `toggle_switch_7` | W | Toggle switch 7 state (0=OFF, 1=ON) |
| 0x06 | [1] | `toggle_switch_8` | W | Toggle switch 8 state (0=OFF, 1=ON) |
| 0x06 | [2] | `toggle_switch_9` | W | Toggle switch 9 state (0=OFF, 1=ON) |
| 0x06 | [3] | `toggle_switch_10` | W | Toggle switch 10 state (0=OFF, 1=ON) |
| 0x06 | [4] | `toggle_switch_11` | W | Toggle switch 11 state (0=OFF, 1=ON) |
| 0x06 | [9:5] | - | Reserved | Reserved for future use |
| 0x07 | [9:0] | `linear_potentiometer_12` | W | Linear potentiometer 12 value (0-1023) |
| 0x08 | [3:0] | `video_timing_id` | W | Video timing mode identifier (0-15) |
| 0x08 | [9:4] | - | Reserved | Reserved for future use |
| 0x09 | [9:0] | `sync_phase_advance_clks` | W | Sync Out pipeline compensation in `vid_clk` pixels: firmware writes the program's `processing_delay_clks` (0 in dual routing) and the core adds its own post-program delay (`C_CORE_SYNC_POST_DELAY`, 4, in RTL). Despite the name the generator applies it as a **delay** of Sync Out relative to the program input, so the jack coincides with the processed video (since `b544ba2063`, VMT-F004). Latched on the same HSYNC edge as `video_timing_id` into the shadow RAM, so it is program-visible as `registers_in(9)`. |
| 0x09 | [15:10] | - | Reserved | Reserved (write as 0; SPI frame uses bits 9-0 only) |
| 0x0A | [6:0] | `h_phase_sync_out` | W | H Phase Out trim for the Sync Out generator (0–127, **64 = 0 px**), added to 0x09 and clamped to 0–1023 (`sync_out_phase_advance_clks`). Applied in **every** configuration; latched into the shadow RAM on the program-input HSYNC edge (`vid_clk`). Firmware asserts it (kept value, default 64) on every program load; the OLED setting that changes it exists on dual routing only. |
| 0x0A | [9:7] | - | Reserved | Reserved (write as 0) |
| 0x0B | [6:0] | `h_phase_analog_in` | W | Dual IO only: H Phase In trim for the EXT analog-in sync path (0–127, **64 = 0 px**), added to the per-timing base delay (`dual_ext_sync_delay_total`). Latched into the shadow RAM on the program-input HSYNC edge like every register, then handed to the `i_hdmi_rx_clk` domain with a two-flop toggle handshake together with the timing id (R7, 2026-09-26). Only the dual configurations elaborate this path; the others forward HDMI RX sync unchanged. |
| 0x0B | [9:7] | - | Reserved | Reserved (write as 0) |
| 0x0C-0x1F | - | - | Reserved | Reserved for future expansion |

### Register Details

**Access Mode:** All registers are **write-only**. The FPGA does not support read operations.

#### Potentiometer Registers (0x00-0x05, 0x07)

**Format:** 10-bit unsigned integer
**Range:** 0-1023 (0x000-0x3FF)
**Resolution:** 10 bits (~0.1% per step)

Potentiometer values are read from ADC inputs and transmitted to the FPGA for real-time video parameter control. The FPGA program is responsible for scaling and mapping these values to meaningful video processing parameters.

**Shadow RAM latch:** The MCU writes the live SPI RAM (`s_spi_ram`); programs read
the shadow copy (`s_spi_ram_d`). On each **HSYNC falling edge** of the program video
input the core latches registers 0x00–0x0B into the shadow RAM (`GEN_SHADOW_RAM_HSYNC`),
which is what `program_top` receives as `registers_in`; the core reads 0x08 (timing id),
0x09 and 0x0A (Sync Out compensation and trim) from the same shadow copy. Line-rate
snapshot of 0x00–0x07 is required for firmware per-line modulation.

#### Switch Register (0x06)

**Format:** Bit field
**Active Bits:** [4:0]

Individual toggle switches are mapped to bits 0-4. Each bit represents the state of one toggle switch:
- `0` = Switch OFF/Open
- `1` = Switch ON/Closed

Bits [9:5] are reserved and should be written as 0.

#### Video Timing ID (0x08)

**Format:** 4-bit unsigned integer in bits [3:0]
**Range:** 0-15 (15 = half-width 1080p, ABI 1.1; reserved in ABI 1.0)

The firmware writes the current video timing mode to register 0x08 once at
program load time, and again whenever the video standard changes. Programs
can read `registers_in(8)(3 downto 0)` to adapt processing to the active
video format.

**Timing ID Values:**

| ID (hex) | ID (binary) | VHDL Constant | Standard | Frame W×H | Clocks/Line | Lines/Frame | Interlaced | Clock |
|----------|-------------|---------------|----------|-----------|-------------|-------------|------------|-------|
| 0x0 | `0000` | `C_NTSC`       | 480i 59.94 Hz  | 720×486   | 858  | 525  | Yes | 13.5 MHz  |
| 0x1 | `0001` | `C_1080I50`    | 1080i 50 Hz    | 1920×1080 | 2640 | 1125 | Yes | 74.25 MHz |
| 0x2 | `0010` | `C_1080I5994`  | 1080i 59.94 Hz | 1920×1080 | 2200 | 1125 | Yes | 74.25 MHz |
| 0x3 | `0011` | `C_1080P24`    | 1080p 24 Hz    | 1920×1080 | 2750 | 1125 | No  | 74.25 MHz |
| 0x4 | `0100` | `C_480P`       | 480p 59.94 Hz  | 720×480   | 858  | 525  | No  | 27 MHz    |
| 0x5 | `0101` | `C_720P50`     | 720p 50 Hz     | 1280×720  | 1980 | 750  | No  | 74.25 MHz |
| 0x6 | `0110` | `C_720P5994`   | 720p 59.94 Hz  | 1280×720  | 1650 | 750  | No  | 74.25 MHz |
| 0x7 | `0111` | `C_1080P30`    | 1080p 30 Hz    | 1920×1080 | 2200 | 1125 | No  | 74.25 MHz |
| 0x8 | `1000` | `C_PAL`        | 576i 50 Hz     | 720×576   | 864  | 625  | Yes | 13.5 MHz  |
| 0x9 | `1001` | `C_1080P2398`  | 1080p 23.98 Hz | 1920×1080 | 2750 | 1125 | No  | 74.25 MHz |
| 0xA | `1010` | `C_1080I60`    | 1080i 60 Hz    | 1920×1080 | 2200 | 1125 | Yes | 74.25 MHz |
| 0xB | `1011` | `C_1080P25`    | 1080p 25 Hz    | 1920×1080 | 2640 | 1125 | No  | 74.25 MHz |
| 0xC | `1100` | `C_576P`       | 576p 50 Hz     | 720×576   | 864  | 625  | No  | 27 MHz    |
| 0xD | `1101` | `C_1080P2997`  | 1080p 29.97 Hz | 1920×1080 | 2200 | 1125 | No  | 74.25 MHz |
| 0xE | `1110` | `C_720P60`     | 720p 60 Hz     | 1280×720  | 1650 | 750  | No  | 74.25 MHz |
| 0xF | `1111` | `C_1080P_HALF` | 1080p 50 / 59.94 / 60 Hz, half-width (ABI 1.1) | 960×1080 | 1100 (1320 at 50 Hz) | 1125 | No | 74.25 MHz (/1.001 at 59.94) |

**SD vs HD classification:**
- **SD modes** (13.5 MHz pixel clock): NTSC (0x0), 480p (0x4), PAL (0x8), 576p (0xC)
- **HD modes** (74.25 MHz pixel clock): All others (0x1-0x3, 0x5-0x7, 0x9-0xF)

**Half-width 1080p (0xF, ABI 1.1, 2026-12-17):** one raster for programs,
960 active pixels by 1080 active lines, progressive, one pixel per 74.25 MHz
clock. The frame rate (50, 59.94 or 60 Hz) is in bits [5:4] of this register
(`00` = 60, `01` = 59.94, `10` = 50; `C_HALF_RATE_*` in `video_timing_pkg.vhd`);
only the core's sync generator reads them, and they are 0 for every other
timing. A program that masks `registers_in(8)(3 downto 0)` is unaffected.
Programs that size themselves from AVID (`auto_resolution_detector`) see the
960-pixel line with no change.

Which programs run it (Lars, 2026-12-17): every program, with no opt-in.
There is no `supported_timings` bit for 0xF; bit 15 stays reserved and must
be 0. The firmware runs 0xF with a program when:

- the program runs any HD timing (`supported_timings` 0, or any HD bit), and
- the package's `bitstream_hd_standalone` TOC entry has the `half_width_core`
  flag (0x00000002). `vmprog_pack.py` sets it on every hd_standalone bitstream
  it packs, because only a bitstream built with this SDK's core has the
  half-width generator (`C_ENABLE_HALF_WIDTH`, hd_standalone only).

Compatibility:

- Old package on new firmware: no flag, so the firmware never runs 0xF with
  it; the 15 standard timings are unchanged. Rebuilding the package with this
  SDK is enough; no source change is needed.
- New package on old firmware: loads and runs as before. Old readers (firmware
  before ABI 1.1, LZX Connect, the storefront reader) test only bit 0 of the
  TOC flags, and the package sets no new header or config bits.

Outputs: standalone only (no input path runs 0xF). Analog: RGB 1V only, sync
from the Sync Out jack. HDMI: the ADV7513 repeats each pixel (clock ×2, 148.5
MHz TMDS) and sends standard 1920×1080p60 / 59.94 / 50 (VIC 16 / 31) with no
repetition signalled to the sink. Analog-in reference adoption (locking the
half-width generator to an input) stays off until it passes on the bench: the
half-width generator exists only in hd_standalone, which free-runs
(`G_LOCK_TO_REF` false), and the generator refuses to elaborate with both
`G_HALF_WIDTH` and `G_LOCK_TO_REF` set.
Parameters are in `config/video_timings_half_width.yaml`.

**Active video (AVID) window: ramp origin (firmware behaviour change, 2026-12-17).**
Programs build ramps from AVID: H counts from the first AVID sample of a line,
V from the first AVID line after V sync. Lars ruled that every H ramp starts at
the first active sample and every V ramp at the first active line, of each field
when interlaced, in every format.

With standalone (internal) sync, the core's sync generator now opens AVID here:

| Timings | Standard | First active line (field 1 / 2) | Active lines per field | First active sample after 0H |
|---|---|---|---|---|
| 0x0 525i | SMPTE 170M / BT.656 | 21 / 283 | 240 | 122 |
| 0x8 625i | BT.656 | 23 / 336 | 288 | 132 |
| 0x4 480p | BT.1358 | 43 | 480 | 122 |
| 0xC 576p | BT.1358 | 45 | 576 | 132 |
| 0x5, 0x6, 0xE 720p | ST 296 | 26 | 720 | 260 |
| 0x1, 0x2, 0xA 1080i | ST 274 | 21 / 584 | 540 | 192 |
| 0x3, 0x7, 0x9, 0xB, 0xD 1080p | ST 274 | 42 | 1080 | 192 |
| 0xF half-width 1080p | ST 274 | 42 | 1080 | 96 |

What changed from earlier releases:

- V: all V blanking used to be lumped at the top of each field, so AVID opened 1-5 lines late:
  - 525i: 23 / 285
  - 625i: 25 / 337
  - 480p: 46
  - 720p: 31
  - 1080i: 23 / 585
  - 1080p: 46
  - 576p was already right.
- H: AVID opened one clock late in every format.
- 525i H: AVID used to open 119 samples after 0H, the CEA-861 480i position.
  It now opens at 122, per BT.656 (Lars, 2026-12-17; `video_timings.yaml`
  h_front 19 to 16). The HDMI transmitter's DE moved with it (ADV7513
  hsync_placement 16, hsync_delay 121), so HDMI still opens DE on the first
  active sample. Together with the one-clock fix, the 525i ramp origin moves
  right by 2 samples (it opened at 120).
- The number of active lines and samples is unchanged, so programs that size themselves from AVID see the same raster. The ramp origin moves up by 1-5 lines and left by one sample.

0H is the generator's HSYNC leading edge: the tri-level zero crossing, or the
sync edge on the Sync Out jack.

With analog input, AVID is the ADV7181C's:

- SD: the firmware programs NTSC V-bit end 0xE6 = 0x84, so field 1 opens on line 21 rather than 20. PAL's default already gives 23 / 336.
- HD/ED: the decoder's DE uses the standard's positions and cannot be adjusted.

With HDMI input, AVID is the source's DE.

The window is generated from `config/video_active_window.yaml` into
`C_VIDEO_AVID_WINDOW_ARRAY` in `video_sync_pkg.vhd`.

SD modes run at 13.5 MHz or 27 MHz (480p/576p are double-rate SD). HD modes
run at 74.25 MHz. The program clock is the video clock in every configuration
(13.5 MHz interlaced SD, 27 MHz 480p/576p, 74.25 MHz HD), so programs always see
one pixel per clock; there is no clock decimation stage.

**VHDL references:**
- Timing ID constants: `fpga/common/rtl/video_timing/video_timing_pkg.vhd`
- Full sync parameters: `fpga/common/rtl/video_sync/video_sync_pkg.vhd` (`C_VIDEO_SYNC_CONFIG_ARRAY`)
- C++ mirror: `videomancer_abi.hpp` (`video_timing_configs[]`)

### Register Summary

| Addr | Field | Description |
|------|-------|-------------|
| 0x00-0x05 | `rotary_potentiometer_1-6` | 10-bit value (0-1023) |
| 0x06 | `toggle_switch_7-11` | Bits [4:0], 0=OFF 1=ON |
| 0x07 | `linear_potentiometer_12` | 10-bit value (0-1023) |
| 0x08 | `video_timing_id` | Bits [3:0], timing mode 0-15 |
| 0x09 | `sync_phase_advance_clks` | Bits [9:0], Sync Out pipeline compensation (applied as a delay) |
| 0x0A | `h_phase_sync_out` | Bits [6:0], Sync Out trim, all configs (64 = center) |
| 0x0B | `h_phase_analog_in` | Bits [6:0], dual IO EXT analog-in sync trim (64 = center) |

#### H Phase Out / In (0x0A, 0x0B)

On **dual routing** configs (`hd_dual`, `sd_dual`), firmware exposes OLED settings
**H Phase Out** and **H Phase In** (settings IDs 17 and 18) that map to SPI
registers 0x0A and 0x0B. Values are 7-bit unsigned (**0–127**); **64 = no trim**
(±64 pixel range). Firmware writes these on program load and when the setting
changes; shell `remote write 10|11 <val>` accepts the same range.

| Register | Domain | Effect |
|----------|--------|--------|
| 0x0A | Sync Out | Trims HS/VS emitted on the Sync Out jack (added to the 0x09 compensation; every configuration) |
| 0x0B | Analog in (EXT) | Trims sync fed to ADV7181 when FPGA drives decoder sync |

Register 0x09 (`sync_phase_advance_clks`) remains the **factory pipeline**
compensation for Sync Out, plus the part of the H Phase Out setting above 0x0A's
range (`split_sync_out_trim`, firmware 1.0.2 and later; the total stays under one line). Firmware sets 0x09 to `processing_delay_clks` in the
analog, HDMI and standalone routings and to 0 in dual routing; the core adds its
post-program delay in RTL (`C_CORE_SYNC_POST_DELAY`, not in dual); user trim is
applied separately via 0x0A (Sync Out, all configurations) and 0x0B (decoder
EXT sync, dual only).

**Access:** 0x0A and 0x0B are latched into the shadow RAM like every other register
and are visible to programs as `registers_in(10)` and `registers_in(11)`; only the
core acts on them. The core applies 0x0A in every configuration and 0x0B only where
it drives the decoder's EXT sync (dual routing).

### Processing delay metadata (vmprog 1.1)

`processing_delay_clks` in the program config is the **true `program_top` input→output
latency in `vid_clk` pixels**, including any IO-align register stages at the
program boundary. Firmware writes SPI register 0x09 as `processing_delay_clks`,
clamped to 1023 (0 in dual routing). The core adds its own post-program delay in
RTL, `C_CORE_SYNC_POST_DELAY` = 4 (blanking 2 + 444→422 sync 2) in
`fpga/core/rtl/core_pkg.vhd`, the single copy of that number since 2026-09-26.
The 4:2:2 cores, which had no post-program delay, were removed the same day.

**Sync Out semantics:** Register 0x09 *delays* Sync Out relative to program
**input** by that many `vid_clk` pixels so the external jack tracks the
pipeline latency and coincides with processed-video H at the encoder / HDMI pins
(under the calibrated per-format `fsync` seeds). The register and port keep the
historical name `phase_advance`; the original implementation advanced the
waveform, which put jack sync twice the pipeline delay ahead of jack video
(VMT-F004, fixed in `b544ba2063`). Program video ports (analog H/V, SOG,
HDMI TX) keep sync on the **same delayed pipeline** as their pixels — they do
not use the Sync Out generator.

**Alignment rule:** `processing_delay_clks` must be **even** (minimum) and should be
**divisible by 4**. Odd totals invert Cb/Cr relative to Sync Out / ADV7393 HSYNC
phase; totals not divisible by 4 break the house IO-align convention used across
embedded programs.

**avid with hsync:** a program's `data_out.avid` must leave with the same latency
as its `data_out.hsync_n` (and its data). The ADV7513 (DE generated from HSYNC)
and the ADV7393 count 4:2:2 Cb/Cr pairs from HSYNC. Since 2026-12-19 the core's
packers restart the chroma phase at each output hsync, anchored by the
hsync-to-avid parity of the program input, so a misaligned or held-high avid no
longer swaps Cb and Cr in a rebuilt bitstream. It still shifts the picture against
the receiver's active window. Check with
`tests/vhdl/run_program_latency.py <program_dir> --config hd_hdmi`.

Declare the same value as `C_PROCESSING_DELAY_CLKS` in VHDL (or set
`processing_delay_clks` explicitly in TOML). Do not report pre-IO-align sync pipe
depth only — that under-counts and misaligns Sync Out after rc.33.

Video timing modes are enumerated in the [Video Timing ID table](#video-timing-id-0x08) above.
Constants defined in `fpga/common/rtl/video_timing/video_timing_pkg.vhd` and
mirrored in C++ via `videomancer_abi.hpp` (`video_timing_configs[]`).

## Implementation

**MCU (RP2040):**
```c
void write_register(uint8_t addr, uint16_t data) {
    uint16_t frame = (0 << 15) | ((addr & 0x1F) << 10) | (data & 0x3FF);
    gpio_put(CS_PIN, 0);
    spi_write16_blocking(spi0, &frame, 1);
    gpio_put(CS_PIN, 1);
}
```

**FPGA:** See `fpga/common/rtl/serial/spi_peripheral.vhd`

