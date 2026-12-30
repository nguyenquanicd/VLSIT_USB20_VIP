# USB20 stimulus and coverage

Block sequences emit individual packets. Use usb20_capture_seq for reception. Match PID, speed and endpoint packet size to the attached device. Use the scheduler for routed transfers.

The active agent supplies cfg to its sequencer. Use the block sequence for combinations or a named variant for a fixed constraint. The sequence randomizes at start if the caller has not randomized it. Each start consumes one configuration. Read last_item after completion. A window holds the sequencer until all slots complete or the watchdog aborts it. Set max_cycles for the entire request. Span counts decoded words.

The opt-in usb20_error_seq drives UNKNOWN_DP for one sample and restores idle. Its exp_chk_id names usb20_chk_pkg::CHECK_ID. Use a four-state simulator for X injection. A peer can accept an invalid transfer or remain stalled. Isolate negative traffic and reset the peer before resuming normal operation. An expected ID does not suppress or confirm the assertion.

## Sequence classes

- usb20_block_seq
- usb20_token_seq
- usb20_sof_seq
- usb20_handshake_seq
- usb20_data_seq
- usb20_zlp_seq
- usb20_capture_seq
- usb20_error_seq

## Example inside a UVM task

```systemverilog
usb20_block_seq s = new();
if (!s.randomize() with { count == 1; }) $fatal;
s.start(agent.sequencer);
```

## Coverage

With en_cov enabled the monitor supplies the subscriber independently of external listeners. COV-USB20-OUTCOME samples malformed and reset-aborted records. COV-USB20-MODES excludes those records and crosses pid with span and each remaining field individually.

Observed fields include pid, high_speed, driven, endpoint. These are coverage definitions. No coverage percentage or compliance result is available.

## Source files

- [hdl/usb20_checker.sv](../hdl/usb20_checker.sv)
- [uvm/usb20_agent.svh](../uvm/usb20_agent.svh)
- [uvm/usb20_coverage.svh](../uvm/usb20_coverage.svh)
- [uvm/usb20_driver.svh](../uvm/usb20_driver.svh)
- [uvm/usb20_item.svh](../uvm/usb20_item.svh)
- [uvm/usb20_monitor.svh](../uvm/usb20_monitor.svh)
- [uvm/usb20_vip_pkg.sv](../uvm/usb20_vip_pkg.sv)
- [uvm/seq/usb20_library.svh](../uvm/seq/usb20_library.svh)


## Sequenced operations

See [multi-step UVM operations](services.md) for command fields and an example.
