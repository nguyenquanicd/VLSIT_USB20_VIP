# USB 2.0 hub port wake and status interrupt

Enable `high_speed` and `split_hub` on the responder and set `hub_address` to the address used by the host. Call `configure_hub_status` before `serve` with the interrupt IN endpoint number and hub class descriptor bytes. The function checks the descriptor length, type, port count and the attachment range. Reserve that IN endpoint for status. If the configuration uses a configuration descriptor, declare the same interrupt endpoint and a maximum packet size large enough for the bitmap. The host can read the hub descriptor through the class GET_DESCRIPTOR request. Device and configuration descriptors remain fixture inputs. The optional [Set Hub Descriptor request](hub_descriptor_update.md) can update the hub descriptor through EP0.

| Event | Hub behavior |
|---|---|
| A suspended downstream FS or LS device drives K while the hub is active | Qualifies continuous K for 2.5 µs and starts the existing downstream resume sequence. A short pulse does not resume the port. |
| Interrupt IN poll while there are no changes | NAK. The status pipe is available after a successful SET_CONFIGURATION. |
| Interrupt IN poll after resume | Return the byte-aligned port-change bitmap with port 1 at bit 1 and higher ports in ascending order. Bit 0 and unused bits are zero. |
| Lost interrupt ACK | Retry the pending bitmap with the same DATA PID. A successful ACK advances the data toggle. |
| Successful CLEAR_FEATURE(C_PORT_SUSPEND) on EP0 | Clear that port's change latch. Other ports remain reported. |

Attach and clock the downstream ports as in [Selective suspend and host resume](hub_port_suspend.md). Match the descriptor's port count to the fixture. In the example, a nine-port descriptor gives a two-byte interrupt payload. Keep the host's SOFs running through resume and the subsequent recovery interval. Schedule the direct hub interrupt pipe alongside downstream traffic with [Hub calendar](hub_calendar.md). Respect the active pipe's poll interval and size and allocate enough sequencer cycles for the calendar length.

Local resume on an awake hub and the optional upstream relay on a globally suspended hub share the port suspend-change notification. The status interrupt reports connection changes, resume, reset completion and reset enable errors, and also reports hub and port power changes when the optional power model is enabled. See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 11.5.1, 11.12.3, 11.12.4 and 11.24.

~~~systemverilog

  import usb20_vip_pkg::*;
  logic clk,rst_n;
  tri dp,dm;
  wire hp,hm,he;
  usb20_if host(clk,rst_n);
  usb20_responder_if hub(clk,rst_n,dp,dm,hp,hm,he);
  assign host.dp_in=dp;
  assign host.dm_in=dm;
  assign dp=host.oe?host.dp_out:1'bz;
  assign dm=host.oe?host.dm_out:1'bz;
  assign dp=he?hp:1'bz;
  assign dm=he?hm:1'bz;
  task automatic enable_status_pipe(output bit ok);
    logic [31:0] descriptor[$];
    descriptor='{11,8'h29,9,8'h11,0,0,0,0,0,8'hff,8'hff};
    hub.high_speed=1;
    hub.split_hub=1;
    hub.hub_address=1;
    host.high_speed=1;
    ok=hub.configure_hub_status(1,descriptor);
    if(!ok) return;
    ok=host.configure_interrupt(1,1,1,2,1);
  endtask

  // Run hub.serve() concurrently after enabling the status pipe.
  task automatic select_hub_and_read_descriptor(output bit ok);
    logic [31:0] response[$];
    host.control_request(1,64'h0000_0000_0001_0900,64,response,ok);
    if(ok) host.control_request(1,64'h000b_0000_2900_06a0,64,response,ok);
  endtask

  task automatic poll_hub(usb20_agent agent);
    usb20_hub_calendar_seq seq=new();
    usb20_service_types::periodic_ep ep;
    ep.addr=1;
    ep.ep=1;
    ep.period=8;
    ep.phase=0;
    ep.read_dir=1;
    ep.iso=0;
    seq.command.p_schedule.push_back(ep);
    seq.command.p_frames=32;
    seq.command.p_ticks_per_slot=60000;
    seq.start(agent.sequencer);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Downstream reset and port disable

See [Implement USB hub downstream reset and port disable](hub_port_reset.md). Runtime qualification remains NOT_RUN.

## Downstream hot plug and speed detection

See [Detect USB hub port attachment and speed](hub_hot_plug.md). Runtime qualification remains NOT_RUN.

## Hub port power and over-current

See [Model USB hub port power groups and overcurrent status](hub_port_power.md). Runtime qualification remains NOT_RUN.

## Global hub resume and downstream wake

See [Propagate USB hub global resume and downstream wake](hub_global_resume.md). Runtime qualification remains NOT_RUN.

## High-speed hub EOF and babble isolation

See [Isolate USB high-speed hub babble at microframe EOF](hub_hs_babble.md). Runtime qualification remains NOT_RUN.

## Hub status change remote wake

See [Wake suspended USB hubs on local status changes](hub_status_wake.md). Runtime qualification remains NOT_RUN.
