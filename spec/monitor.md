# USB 2.0 · USB FS and HS packet boundaries

## Usage

Decode NRZI and bit stuffing from the driven or resolved pair. Extract PID, token fields, split_token, data bytes and the observed CRC. driven identifies locally driven traffic. FS uses SE0 and return to J. HS uses its sync and end pattern.

Connect agent.monitor.transfers to a subscriber of usb20_transfer. The existing samples port continues to publish usb20_sample on the reference clock. Set cfg.en_monitor_ap to zero to suppress decoded publication. cfg.en_cov controls pin coverage construction and cfg.trace_en enables transaction logging.

The monitor holds an objection while a transfer is open. Its outstanding_ap publishes the current count, and in_reset records sampled reset state. cfg.drain_time_ns adds phase drain time. cfg.decode_limit defaults to 200000 sample clocks and zero disables expiration. Expiration flushes partial records with malformed set. Sampled reset publishes unfinished records with aborted_by_reset set before clearing the decoder.

For serial links choose a reference rate that resolves every protocol transition. Only the fields visible at sampled edges can be reconstructed.

The base driver calls item_done at completion, including cancellation. The completion enum distinguishes OK, ERROR, ABORTED_BY_RESET and TIMEOUT. The existing status is the BFM return code. Subclasses can override pre_drive, post_drive and post_observe. Payload comparison excludes timing, completion and diagnostic metadata. All scalar and queue payload fields retain physical positions. For a list of fields consult do_compare in the item and monitor sources.

Each published object is a new observation. Call clone() before retaining or modifying a received transaction.

## Integration

Set monitor_hs to the active speed. Supply one sample per bit at the link bit clock.

Use sim/usb20_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [uvm/usb20_agent.svh](../uvm/usb20_agent.svh)
- [uvm/usb20_cfg.svh](../uvm/usb20_cfg.svh)
- [uvm/usb20_driver.svh](../uvm/usb20_driver.svh)
- [uvm/usb20_item.svh](../uvm/usb20_item.svh)
- [uvm/usb20_monitor.svh](../uvm/usb20_monitor.svh)

See [target behavior](peer_modes.md), [combined transfers](combinations.md), [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — USB 2.0 chapters 7–9. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## High-speed PING and packet CRC

The decoder checks CRC5 for token and SPLIT fields and CRC16 for data including zero-length packets. Use usb20_ping_seq on the high-speed host. Set command.p_addr, command.p_ep and retry_limit. Only NAK triggers a retry. history contains returned PIDs in attempt order. ACK is 2, NAK is 10 and STALL is 14. Check command.completion first. The device responder uses stalled and ping_busy per endpoint and ignores isochronous OUT PING. A PING leaves the DATA toggle unchanged.


## Bulk transfers

See [host retries, endpoint queues and passive observation](bulk.md).

## Alternate settings

See [interface selection](interfaces.md) for GET_INTERFACE, SET_INTERFACE and descriptor-based endpoint routing.
