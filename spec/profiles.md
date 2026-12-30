# USB 2.0 · HS SPLIT tokens, control and bulk phases, HID and CDC helpers

## Usage

Call split_phase separately for start and complete in scheduled microframes. Retry complete on NYET (6). split_token exposes raw S and E fields. Use hid_get_report, cdc_line_coding or class_request on endpoint zero. capture_timeout selects receive ticks. Zero uses a packet bound. Zero periodic cost selects a conservative estimate. usb20_trace_if.replay accepts increasing time in ns and D+/D- voltages in volts as whitespace-separated triples. Set threshold_v and idle_v for the link. Observe differential peak, common mode and interpolated crossing intervals.

## Integration

The scheduler owns the link. Reserve enough bandwidth and use the correct HS bit tick. Oversubscribed endpoints report missed reservations. See [USB 2.0 split transactions](https://www.usb.org/document-library/usb-20-specification).

Use sim/usb20_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/usb20_block.svh](../hdl/usb20_block.svh)
- [hdl/usb20_if.sv](../hdl/usb20_if.sv)
- [hdl/usb20_profile.sv](../hdl/usb20_profile.sv)

See [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — USB 2.0 chapters 7–9. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## Periodic interrupt and isochronous hub splits

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## SOF scheduling with multiple periodic hub routes

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## HID and CDC control responses plus high-speed hub translation

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.
