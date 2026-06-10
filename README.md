# NASDAQ ITCH 5.0 Feed Handler (FPGA)

A VHDL implementation of a hardware feed handler for **NASDAQ TotalView-ITCH 5.0**, delivered over **MoldUDP64 / UDP / IPv4**. The design ingests a 64-bit AXI-stream carrying IP-layer packets, parses the UDP/MoldUDP64 headers, frames individual ITCH messages, and dispatches/extracts fields for the five core order-book message types (Add, Delete, Cancel, Replace, Execute).

## Scope

- The input stream begins at the **IPv4 header** (Ethernet de-framing/realignment is assumed to happen upstream and is **out of scope** — see Future Work).
- Only the five order-lifecycle ITCH message types listed above are decoded; other ITCH message types pass through the framer but are not extracted.
- Output is intended to feed a downstream order-book / matching engine via the per-message `*_valid` + field buses.

## Architecture

Top-level entity: **`top_layer`** (`rtl/toplayer.vhd`)

```
s_axis (64-bit AXI stream, IP-layer packets)
        |
        v
 udpheader_parser  -- parses IPv4/UDP/MoldUDP64 headers (src/dst IP, ports,
        |             payload length, MoldUDP session id, sequence #, msg count)
        v
 message_framer    -- slices the MoldUDP64 payload into individual ITCH
        |             messages (msg_valid, msg_start_offset, msg_length, msg_count)
        v
 itch_dispatcher   -- decodes the ITCH message type byte and asserts the
        |             matching *_order_en strobe
        v
 +----------------+----------------+----------------+----------------+
 |  Add Order     |  Delete Order  |  Cancel Order  |  Replace Order  | + Execute Order
 |  Extractor     |  Extractor     |  Extractor     |  Extractor      |   Extractor
 +----------------+----------------+----------------+----------------+
        |
        v
 add/del/can/rep/exe_order_valid + decoded fields (1-cycle delayed,
 gated by downstream_ready)
```

Each extractor outputs a `*_order_valid` strobe and the decoded fields for its message type (order reference number, shares, price, stock symbol, locate code, match number, etc.). The final output stage (`tdata_d` / `tvalid_d` / `tlast_d` registers in `top_layer`) is gated by `downstream_ready`, providing simple one-cycle backpressure support to a downstream consumer.

**Latency**: from the last byte of an ITCH message arriving on `s_axis`, the corresponding `*_order_valid` and decoded fields are available **2 clock cycles** later.

## Repository Structure

```
rtl/        Synthesizable VHDL sources (top_layer + parser/framer/dispatcher/extractors)
sim/        ModelSim testbenches
synthesis/  Synthesis-only wrapper(s) (fpga_top.vhd - alternate top-level for pin reduction)
docs/       Synthesis reports and screenshots
archive/    Superseded/older module versions, kept for reference
```

## Verification

`sim/toplayer_tb.vhd` exercises `top_layer` end-to-end across 4 scenarios:

1. Baseline single-message framing and extraction.
2. Back-to-back messages.
3. (Additional framing/dispatch edge cases.)
4. `downstream_ready` backpressure — verifies the output stage correctly stalls and resumes the AXI-stream output when the downstream consumer deasserts `downstream_ready`.

Additional focused testbenches cover individual blocks:
`messageframer_tb.vhd`, `dispatcher_tb.vhd`, `tb_udpheader_parser.vhd`, `replace_order_extractor_tb.vhd`, `framer_boundary_tb.vhd`, `toplayer_del_exe_tb.vhd`.

Waveform screenshots: [`docs/modelsim screenshots/`](docs/modelsim%20screenshots/)

## Synthesis Results (Quartus Prime, Cyclone 10 GX)

- **Top-level**: `top_layer`, with all I/O ports configured as virtual pins (block-level analysis, no physical board target).
- **Clock constraint**: 156.25 MHz (6.4 ns period), `set_input_delay`/`set_output_delay` of 0 ns as placeholder I/O constraints.
- **Resource usage**: 3372 logic cells.
- **Result**: Fmax = 171 MHz against a 156.25 MHz target (~9.4% margin). Setup, hold, and minimum pulse width all close with positive slack.

Reports and screenshots: [`docs/quartus_synthesis/`](docs/quartus_synthesis/)

> Note: the 0 ns I/O delay constraints are a standard placeholder for block-level timing analysis without a real board/pinout. They bring all I/O paths into the Fmax/slack analysis, which is part of why Fmax is lower here than an unconstrained synthesis-only estimate.

## Synthesis Results (Vivado, Artix UltraScale+)

- **Part**: `xcau15p-ffvb676-2-e`.
- **Clock constraint**: 156.25 MHz (6.4 ns period).
- **I/O constraints**: `set_false_path` on all non-clock input/output ports (replacing the 0 ns `set_input_delay`/`set_output_delay` placeholders, which caused hold violations on this part).
- **Result**: Implementation complete, all user-specified timing constraints met — WNS = +3.403 ns (setup), WHS = +0.043 ns (hold), 0 failing endpoints across setup/hold/pulse width.

Reports, constraints, and screenshot: [`docs/vivado_synthesis/`](docs/vivado_synthesis/)

## Future Work

- **Async FIFO / clock-domain crossing (CDC)** between the input stream clock domain and a downstream consumer clock domain.
- **Ethernet de-framing/realignment module** to extend the pipeline to start at the Ethernet frame rather than assuming IP-aligned input.
