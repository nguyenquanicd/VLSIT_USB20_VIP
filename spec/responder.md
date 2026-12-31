# USB 2.0 responder

Full-speed endpoint responder with SETUP decoding, descriptor reads, deferred address assignment, configuration and endpoint queues. Digital high-speed chirp stimulus.

## Connection

Compile sim/usb20_vip.f with UVM. Use usb20_responder_if on the peer side and connect external pins by name. clk is the reference clock and rst_n is asynchronous active low. The usb20_responder component in usb20_vip_pkg is a separate active component. Do not attach another active driver to its outputs. For non-default interface parameters, call serve directly from the testbench instead of using the default-width component.

~~~systemverilog
// In the build phase of an environment that owns a virtual interface named bus
uvm_config_db #(virtual usb20_responder_if)::set(this,"peer","vif",bus);
peer = usb20_vip_pkg::usb20_responder::type_id::create("peer",this);
~~~

Declare peer as usb20_vip_pkg::usb20_responder. The enclosing test owns phase objections. In UVM, subscribe to peer.observed. In direct mode, fork bus.serve() once and consume bus.requests directly. Do not use both consumers concurrently.

## Response policy

Use usb20_responder_pkg::packet for exchanges. The fields data, mask and side are 32-bit queues. Transfer ownership after posting. The default next_reply policy consumes a preloaded bus.replies entry or returns an empty zero-delay packet. Set blocking_reply only when a policy is ready to supply packets before their deadline. Missing data reads as zero. A reset cancels the in-flight task. Legacy queue contents persist by default. Set flush_on_reset to discard stale policy entries.

Populate descriptors[(type<<8)|index] and in_queue[endpoint] with byte packets. Use the external rst_n for bus reset. Pre-segment endpoint payloads. Call chirp outside service. The IN handshake wait is bounded by host_ack_timeout.

## Limits

The scheduler owns the link. Reserve enough bandwidth and use the correct HS bit tick. Oversubscribed endpoints report missed reservations. See [USB 2.0 split transactions](https://www.usb.org/document-library/usb-20-specification). See [extension API](extensions.md) for details. No qualification results.

## Companion API

Use host_packet with PID 5 and an externally scheduled frame number. host_transaction handles one IN, OUT or SETUP transaction. control_request packs setup bytes in wire order starting at the low byte. Issue GET_DESCRIPTOR, SET_ADDRESS and SET_CONFIGURATION through this API. Bound response time externally.

Use standalone interface tasks only with the corresponding driver quiescent, reset released and an external timeout. Do not run a second service loop on the same pins.


## Extended profile

[HS packet timing, chirp detection, device enumeration and periodic endpoint scheduler](extensions.md). The extended profile documents optional modes beyond the baseline above. Verification is deferred.


## HS SPLIT tokens, control and bulk phases, HID and CDC helpers

See the [profile API and configuration](profiles.md). Runtime qualification is deferred.


## Periodic interrupt and isochronous hub splits

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## SOF scheduling with multiple periodic hub routes

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## HID and CDC control responses plus high-speed hub translation

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.


## Endpoint-routed IN packets

Use peer.post with packet.id set to endpoint 1 through 15. The UVM wrapper now enqueues a copy in in_queue[id], the queue actually consumed on IN. Pre-segment transfers into endpoint-sized payloads. Endpoint zero uses the control engine. In direct mode continue to use bus.in_queue[ep].

The generic replies mailbox does not feed device IN traffic. Existing code using the UVM post method must now supply a valid nonzero endpoint. Invalid endpoint IDs are fatal.

### Reset and ownership

Each observation is a packet snapshot with a monotonically increasing ticket and the current reset epoch. The UVM post method copies its argument. Configure flush_on_reset before service to discard pending requests and queued responses at an asserted reset during service. This includes any keyed policies, AXI read replies, UART mirror or USB endpoint queues present in this interface. Configuration tables and mapped storage remain separate. The default retains queued traffic. Direct users can call discard_queued while service is quiescent. Runtime qualification remains deferred.


## Bulk transfers

See [host retries, endpoint queues and passive observation](bulk.md).


## Downstream USB ports

See [transaction translator wiring and completion handling](downstream.md).

## Alternate settings

See [interface selection](interfaces.md) for GET_INTERFACE, SET_INTERFACE and descriptor-based endpoint routing.

## Configuration discovery

See [enumeration](enumeration.md) for descriptor inventory, deferred selection, switching by value and unconfiguration with readback.

## Endpoint queue limits and retries

See [token recovery and bounded IN admission](token_recovery.md) for missing handshakes, duplicate data and endpoint counters.

## High-speed suspend and resume

See [Suspend and resume direct USB High-speed links without retraining](hs_suspend_resume.md). Runtime qualification remains NOT_RUN.

## High-speed remote wakeup

See [Support device initiated remote wakeup on direct USB High-speed links](hs_remote_wakeup.md). Runtime qualification remains NOT_RUN.

## High-speed reset and chirp negotiation

See [Negotiate USB high speed during direct port reset](hs_reset_negotiation.md). Runtime qualification remains NOT_RUN.

## High-speed test modes and port indicators

See [Add USB high-speed test modes and hub port indicators](hs_test_modes.md). Runtime qualification remains NOT_RUN.
