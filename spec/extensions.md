# USB 2.0 · HS packet timing, chirp detection, device enumeration and periodic endpoint scheduler

## API

Use high_speed on both peers with one reference cycle per bit. detect_chirps recognizes alternating K/J intervals and host_negotiate recognizes device K before driving pairs. Switch the external reference clock as needed. After reset, enumerate_device reads the initial descriptor, assigns an address, requests full descriptors and selects the first configuration. run_periodic accepts endpoint descriptors with phase, period and a reserved slot cost in clocks. Set iso_in and iso_out on the target for unacknowledged transfers. The scheduler counts skipped reservations in missed.

## Integration limits

The scheduler owns the link. Reserve enough bandwidth and use the correct HS bit tick. Oversubscribed endpoints report missed reservations. See [USB 2.0 split transactions](https://www.usb.org/document-library/usb-20-specification).

Use the updated sim/usb20_vip.f from the repository root with UVM compiled first. Additional standalone interfaces and modules require explicit instantiation. The default UVM agent does not automatically enable them. Run standalone tasks only while their pins have no other active driver. Provide external reset and timeout handling.

## Source map

- [hdl/usb20_responder_if.sv](../hdl/usb20_responder_if.sv)
- [hdl/usb20_if.sv](../hdl/usb20_if.sv)
- [hdl/usb20_block.svh](../hdl/usb20_block.svh)

## Reference and evidence

Design reference — USB 2.0 chapters 7–9. Development source only. Simulation, conformance, coverage, mutation and independent RTL qualification are NOT_RUN. Never substitute these stimulus utilities for a separately sourced RTL DUT.


## HS SPLIT tokens, control and bulk phases, HID and CDC helpers

See the [profile API and configuration](profiles.md). Runtime qualification is deferred.


## Periodic interrupt and isochronous hub splits

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## SOF scheduling with multiple periodic hub routes

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## HID and CDC control responses plus high-speed hub translation

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.

## High-speed reset and chirp negotiation

See [Negotiate USB high speed during direct port reset](hs_reset_negotiation.md). Runtime qualification remains NOT_RUN.
