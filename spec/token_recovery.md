# USB endpoint queue admission and token recovery

Configure packet capacities on the responder before posting transfers. The example reserves three IN entries for two full-speed 64-byte packets and a terminating zero-length packet. Connect the resolved USB signals and supply the bit clock independently.

```systemverilog
  logic clk,rst_n,dp_in,dm_in;
  wire dp_out,dm_out,oe;
  usb20_responder_if peer(clk,rst_n,dp_in,dm_in,dp_out,dm_out,oe);
  initial begin
    logic [31:0] bytes[$];
    peer.in_capacity[2]=3;
    peer.out_capacity[2]=2;
    repeat(128) bytes.push_back(8'h5a);
    if(!peer.post_bulk_in(2,64,bytes,1))
      $fatal(1,"Unable to enqueue two packets and a ZLP");
    peer.serve();
  end

## Admission

in_capacity[ep] counts queued packets including the unacknowledged head. Zero preserves unlimited admission. post_bulk_in validates the whole byte queue and checks space for every segment including any ZLP before adding entries. A failed admission leaves the queue unchanged. Use try_post_in for an individual prebuilt packet with id from 1 to 15. The UVM responder exposes both functions. Its post task treats a rejected packet as fatal. Direct writes to in_queue bypass these limits.

A completed SET_INTERFACE clears both IN and OUT queues for affected directions. Other interfaces retain their data. Reset always discards the saved token. Use flush_on_reset to clear queued endpoint payloads too.

## Missing handshake or payload

For non-isochronous IN transactions host_ack_timeout limits the wait for the start of the response. Once a packet starts, the link capture watchdog bounds its completion. Only a valid ACK advances the data toggle and consumes the head or commits pending EP0 status changes.

If a valid IN, OUT, SETUP, SOF, PING or SPLIT token arrives in the ACK slot or in place of expected OUT data, the responder retains the decoded token for its next dispatch. The downstream token in a valid split still follows the split path. Invalid packets and CRC failures are discarded. Recovered tokens undergo the normal address, speed and endpoint checks. An OUT retry with an unexpected data toggle is ACKed without consuming another buffer slot.

## Counters

recovered_tokens counts saved tokens including tokens subsequently addressed elsewhere. Per-endpoint missed_ack counts unsuccessful IN handshake waits. duplicate_out counts unexpected non-isochronous OUT toggles. admission_failures counts queue capacity refusals. Counters persist across reset.

See [bulk transfer handling](bulk.md) for host retry and PING behavior. Runtime qualification remains NOT_RUN.
