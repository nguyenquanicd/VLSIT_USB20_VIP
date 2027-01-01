# USB hub port power and over-current

Enable the digital power model with the final argument of `configure_hub_status` before `serve`. Use a hub descriptor with ganged (0) or per-port (1) logical power switching in wHubCharacteristics. The over-current mode selects global (0), per-port (1) or no reporting (1x). The default model leaves ports powered for fixed fixtures. Managed downstream workers use DETECT_CONNECTION or AUTO_SPEED. Declared ports can be empty.

By default the ganged modes use a single circuit and per-port modes use one circuit per port. With the appropriate per-port descriptor fields, use `set_hub_port_groups(port, supply, fault)` before `serve` to map ports to shared switches and assign independent over-current circuits. The supply and fault group identifiers are port numbers used as circuit identifiers. In the example, ports 1 and 2 share VBUS but have separate over-current circuits. Complete SET_CONFIGURATION on EP0 before operating the power model.

| Operation | Effect |
|---|---|
| SET_FEATURE(PORT_POWER) | Logically powers the addressed port and starts its physical group switch if needed. Connection detection starts after bPwrOn2PwrGood, expressed in 2 ms units. |
| CLEAR_FEATURE(PORT_POWER) | Logically powers down the addressed port, clears its connection and aborts downstream work. Shared VBUS stays on while another port in the same power group is requested. |
| set_hub_overcurrent | Inject or remove a fault on a selected protection circuit. Pass 0 for global mode or a representative port for per-port mode. Affected switches are disabled, including any ports sharing those switches. |
| set_hub_local_power_lost | Change the local power condition of a self-powered configured hub. Losing local power disables the ports. |
| GET_STATUS and CLEAR_FEATURE | Read port and hub status and clear C_PORT_OVER_CURRENT, C_HUB_OVER_CURRENT or C_HUB_LOCAL_POWER independently. The interrupt bitmap uses bit zero for hub changes and one bit per port for port changes. |

The testbench can observe `hub.port_vbus[port]` to drive the device's VBUS indication or gate its pull-up. PORT_POWER reports logical port state. After a fault clears, explicitly power affected ports back on. Connection debounce and reset still apply before traffic resumes.

The fault inputs model status and switch behavior at the digital boundary. For a self-powered hub with a continuously supplied VBUS, use the [unswitched VBUS profile](hub_unswitched_power.md). See the [USB 2.0 specification](https://www.usb.org/document-library/usb-20-specification), sections 11.11, 11.12.5 and 11.24.2.

~~~systemverilog

  logic clk,rst_n;
  wire hp,hm,he;
  tri dp,dm;
  usb20_if host(clk,rst_n);
  usb20_responder_if hub(clk,rst_n,dp,dm,hp,hm,he);
  assign host.dp_in=dp;
  assign host.dm_in=dm;
  assign dp=host.oe?host.dp_out:1'bz;
  assign dm=host.oe?host.dm_out:1'bz;
  assign dp=he?hp:1'bz;
  assign dm=he?hm:1'bz;

  task automatic set_up(output bit ok);
    logic [31:0] descriptor[$];
    descriptor='{9,8'h29,3,8'h09,0,5,0,0,8'hff};
    hub.high_speed=1;
    hub.split_hub=1;
    hub.hub_address=1;
    hub.self_powered=1;
    host.high_speed=1;
    ok=hub.configure_hub_status(1,descriptor,1);
    if(ok) ok=hub.set_hub_port_groups(2,1,2);
  endtask

  task automatic power_port(input byte unsigned port_number,
                            input bit on,output bit ok);
    logic [31:0] data[$];
    host.control_request(1,{16'd0,8'd0,port_number,16'd8,on?16'h0323:16'h0123},
                         64,data,ok);
  endtask

  task automatic port2_fault(input bit active,output bit ok);
    ok=hub.set_hub_overcurrent(2,active);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Hub status change remote wake

See [Wake suspended USB hubs on local status changes](hub_status_wake.md). Runtime qualification remains NOT_RUN.
