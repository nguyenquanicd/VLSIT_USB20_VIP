# USB hub transaction translator recovery

The high-speed split hub accepts the TT class requests on EP0 after configuration. The default uses a TT per downstream port. Set `hub.tt_shared=1` before serving to use a single TT. In that mode downstream transaction launches are serialized across attached ports, and TT control requests use index 1. In per-port mode use the physical port number. Advertise the corresponding device and interface protocol in descriptors supplied by the fixture.

| Request | Effect |
|---|---|
| CLEAR_TT_BUFFER (8) | Clear the selected non-periodic buffer. Encode endpoint, device address, endpoint type and direction in wValue. An unoccupied matching buffer is a no-op. |
| STOP_TT (11) | Stop accepting new split work and hold queued translation jobs for the selected TT. An in-flight downstream packet may finish on the wire. |
| GET_TT_STATE (10) | After STOP_TT, read a bounded diagnostic snapshot with wValue zero. The response starts with four zero flag bytes and version byte 1, then four unsigned little-endian 24-bit counts for held jobs, active jobs, cached results and partial ISO transfers. wLength truncates the snapshot. |
| RESET_TT (9) | Discard buffered work and reopen the selected TT. Downstream power, attachment, address and port state are preserved. |

Mutating requests apply after the successful status stage. An earlier canceled work item cannot republish its completion. Port SOFs, keep-alives and resume jobs use their own path and remain available. Under per-port recovery, other TTs retain their queued transactions. Manually injected completions should identify the endpoint type in `packet.meta[18:17]` so CLEAR_TT_BUFFER can distinguish control from bulk entries.

Continue to place periodic and bulk traffic with the host calendar. The shared translator serializes wire execution and does not model a silicon implementation's exact buffer depth. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 11.24.2.3 and 11.24.2.8 through 11.24.2.11.

~~~systemverilog

  task automatic clear_tt_buffer(virtual usb20_if host,
      input bit [6:0] hub_addr,device_addr,
      input bit [3:0] endpoint,input bit [1:0] endpoint_type,
      input bit read_dir,input byte unsigned tt_index,output bit ok);
    logic [31:0] data[$];
    bit [15:0] target;
    target={read_dir,2'b00,endpoint_type,device_addr,endpoint};
    host.control_request(hub_addr,{16'd0,8'd0,tt_index,target,16'h0823},64,data,ok);
  endtask

  task automatic stop_tt(virtual usb20_if host,input bit [6:0] hub_addr,
      input byte unsigned tt_index,output bit ok);
    logic [31:0] data[$];
    host.control_request(hub_addr,{16'd0,8'd0,tt_index,16'd0,16'h0b23},64,data,ok);
  endtask

  task automatic read_tt(virtual usb20_if host,input bit [6:0] hub_addr,
      input byte unsigned tt_index,output logic [31:0] data[$], output bit ok);
    host.control_request(hub_addr,{16'd17,8'd0,tt_index,16'd0,16'h0aa3},64,data,ok);
  endtask

  task automatic reset_tt(virtual usb20_if host,input bit [6:0] hub_addr,
      input byte unsigned tt_index,output bit ok);
    logic [31:0] data[$];
    host.control_request(hub_addr,{16'd0,8'd0,tt_index,16'd0,16'h0923},64,data,ok);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Host TT control and recovery

See [Host control and recovery of USB 2.0 transaction translators](host_tt_control.md). Runtime qualification remains NOT_RUN.
