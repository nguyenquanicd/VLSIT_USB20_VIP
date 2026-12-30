# USB 2.0 · Periodic interrupt and isochronous hub splits

## Usage

Call periodic_split at an allocated HS microframe boundary. Set slot_ticks to HS bit clocks per microframe. The task fragments FS ISO OUT at 188 bytes, issues interrupt or ISO IN complete splits from offset two and collects MDATA until DATA0. result carries the last PID, 0 on local failure and 3 after unacknowledged ISO OUT. Supply complete_slots within the reserved window. Only complete IN data replaces payload.

## Integration

The scheduler owns the link. Reserve enough bandwidth and use the correct HS bit tick. Oversubscribed endpoints report missed reservations. See [USB 2.0 split transactions](https://www.usb.org/document-library/usb-20-specification).

Use sim/usb20_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/usb20_block.svh](../hdl/usb20_block.svh)

See [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — USB 2.0 chapters 7–9. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## SOF scheduling with multiple periodic hub routes

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## HID and CDC control responses plus high-speed hub translation

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.
