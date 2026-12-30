# USB 2.0 · HS packet timing, chirp detection, device enumeration and periodic endpoint scheduler

## API

Use high_speed on both peers with one reference cycle per bit. detect_chirps recognizes alternating K/J intervals and host_negotiate recognizes device K before driving pairs. Switch the external reference clock as needed. After reset, enumerate_device reads the initial descriptor, assigns an address, requests full descriptors and selects the first configuration. run_periodic accepts endpoint descriptors with phase, period and a reserved slot cost in clocks. Set iso_in and iso_out on the target for unacknowledged transfers. The scheduler counts skipped reservations in missed.

## Integration limits

Direct-link digital FS/HS. Set deadlines and transaction cost in the harness. No hub split transactions, device class drivers or electrical compliance measurements.

Use the updated sim/usb20_vip.f from the repository root with UVM compiled first. Additional standalone interfaces and modules require explicit instantiation. The default UVM agent does not automatically enable them. Run standalone tasks only while their pins have no other active driver. Provide external reset and timeout handling.

## Source map

- [hdl/usb20_responder_if.sv](../hdl/usb20_responder_if.sv)
- [hdl/usb20_if.sv](../hdl/usb20_if.sv)
- [hdl/usb20_block.svh](../hdl/usb20_block.svh)

## Reference and evidence

Design reference — USB 2.0 chapters 7–9. Development source only. Simulation, conformance, coverage, mutation and independent RTL qualification are NOT_RUN. Never substitute these stimulus utilities for a separately sourced RTL DUT.
