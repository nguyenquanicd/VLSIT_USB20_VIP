// SPDX-License-Identifier: Apache-2.0
package usb20_responder_pkg;
  timeunit 1ns; timeprecision 1ps;
  class packet;
    longint unsigned ticket;
    int unsigned epoch;
    bit needs_reply,cancelled;
    usb20_service_types::iso_pipe stream;
    bit [63:0] address;
    bit [31:0] id,meta,code;
    bit write;
    int unsigned delay_cycles,count;
    logic [31:0] data[$],mask[$],side[$];
    function logic [31:0] word(int unsigned i);
      return i<data.size()?data[i]:0;
    endfunction
    function logic [31:0] strobe(int unsigned i);
      return i<mask.size()?mask[i]:'1;
    endfunction
    function logic [31:0] aux(int unsigned i);
      return i<side.size()?side[i]:0;
    endfunction
  endclass
endpackage

interface usb20_responder_if  (
  input logic clk,rst_n,
  input logic dp_in,dm_in,output wire dp_out,dm_out,oe
);
  timeunit 1ns; timeprecision 1ps;
  import usb20_responder_pkg::*;
  mailbox #(packet) requests=new();
  mailbox #(packet) replies=new();
  bit blocking_reply=0;
  bit running=0;
  bit flush_on_reset=0;
  int unsigned reset_epoch=0;
  task automatic next_reply(output packet p);
    if(blocking_reply) replies.get(p);
    else if(!replies.try_get(p)) p=new();
  endtask

  usb20_if link(clk,rst_n);
  bit high_speed=0,split_hub=0,fs_repeater_enable=0;
  bit fs_pre_active,fs_pre_payload;
  bit lpm_enable,lpm_busy,lpm_low_speed,lpm_besl_enable,lpm_device_wake,lpm_recovering;
  bit hub_l1_wake_pending;
  int unsigned lpm_eor_serial;
  bit lpm_ls_retry_rx;
  realtime lpm_ls_retry_until;
  bit [3:0] lpm_accepted_ep;
  bit lpm_entry_pending,lpm_duplicate_window,lpm_asleep,lpm_hs_eor,lpm_wake_busy,lpm_bus_reset;
  realtime lpm_enter_at,lpm_entered_at,lpm_resume_service_at;
  usb20_chk_pkg::lpm_attributes_t lpm_accepted;
  longint unsigned lpm_entries,lpm_resumes,lpm_wake_signals;
  wire [127:1] fs_ls_returning;
  function automatic bit hub_class_active();
    return high_speed?split_hub:fs_repeater_enable;
  endfunction
  bit [6:0] hub_address=1;
  assign link.dp_in=dp_in;
  assign link.dm_in=dm_in;
  bit fs_eof_eop_oe,fs_eof_eop_j;
  assign dp_out=fs_eof_eop_oe?fs_eof_eop_j:link.dp_out;
  assign dm_out=fs_eof_eop_oe?1'b0:link.dm_out;
  assign oe=link.oe || fs_eof_eop_oe;
  packet descriptors[int],in_queue[16][$];
  bit dual_speed_descriptors;
  packet speed_device[2],speed_qualifier[2];
  packet speed_configuration[bit [8:0]],speed_configuration_by_value[bit [8:0]];
  int unsigned speed_config_count[2];
  logic [31:0] control[$];
  localparam int HUB_DESCRIPTOR_KEY=16'h2900, BOS_DESCRIPTOR_KEY=16'h0f00;
  localparam int SET_HUB_DESCRIPTOR=7;
  localparam int SET_STRING_DESCRIPTOR=256;
  bit hub_descriptor_writable;
  packet pending_hub_descriptor;
  packet localized_strings[bit [23:0]];
  bit string_writable[bit [23:0]],string_languages[bit [15:0]];
  bit [23:0] string_write_key;
  packet pending_string_descriptor;
  bit string_status_pending;
  int unsigned hub_status_ep,hub_port_count;
  logic [31:0] hub_status_packet[$];
  int unsigned max_packet=64,device_address,configuration,frame_number;

  function automatic bit configure_string_descriptor(input logic [7:0] index,
      input logic [15:0] langid,input logic [31:0] bytes[$],input bit writable=0);
    packet descriptor;
    bit [23:0] key;
    if(running || $isunknown({index,langid}) || !index || !langid ||
       !usb20_service_types::valid_string_descriptor(bytes) ||
       (!string_languages.exists(langid) && string_languages.num()>=126)) return 0;
    key={langid,index};
    descriptor=new();
    descriptor.data=bytes;
    descriptor.count=bytes.size();
    localized_strings[key]=descriptor;
    string_languages[langid]=1;
    string_writable[key]=writable;
    return 1;
  endfunction

  function automatic void get_localized_string(input logic [31:0] setup[$],input int unsigned length);
    bit [23:0] key;
    packet descriptor;
    key={setup[5][7:0],setup[4][7:0],setup[2][7:0]};
    if(setup[0]!==8'h80 || $isunknown({setup[5][7:0],setup[4][7:0],setup[2][7:0]})) begin
      stalled[0]=1;
      return;
    end
    if(key==0) begin
      control='{32'(2+2*string_languages.num()),32'd3};
      foreach(string_languages[id]) begin
        control.push_back(32'(id[7:0]));
        control.push_back(32'(id[15:8]));
      end
    end else if(localized_strings.exists(key)) begin
      descriptor=localized_strings[key];
      control=descriptor.data;
    end else stalled[0]=1;
    while(control.size()>length) void'(control.pop_back());
  endfunction
  // One opt-in implicit pattern anchor per direction and endpoint.
  bit [15:0] synch_frame_in,synch_frame_out;
  bit [31:0] synch_anchor_valid;
  bit [10:0] synch_anchor[32],synch_last_frame;
  bit synch_sof_seen;

  function automatic bit supports_synch_frame(input bit [7:0] endpoint_address);
    bit [3:0] ep;
    ep=endpoint_address[3:0];
    return configuration!=0 && ep!=0 && endpoint_address[6:4]==0 &&
           interfaces.enabled(endpoint_address[7],ep) &&
           (endpoint_address[7]?(iso_in[ep] && synch_frame_in[ep]):
                                (iso_out[ep] && synch_frame_out[ep]));
  endfunction

  function automatic bit rearm_synch_frame(input bit [7:0] endpoint_address);
    if(!supports_synch_frame(endpoint_address)) return 0;
    synch_anchor_valid[{endpoint_address[7],endpoint_address[3:0]}]=0;
    return 1;
  endfunction

  function automatic void track_synch_sof(input bit [10:0] frame);
    bit boundary;
    // Eight HS SOFs share the classic frame number. Initial attachment may
    // occur mid-frame, so start capturing after the first change.
    boundary=synch_sof_seen ? frame!=synch_last_frame : !high_speed;
    synch_last_frame=frame;
    synch_sof_seen=1;
    if(!boundary) return;
    for(int ep=1;ep<16;ep++) begin
      for(int dir=0;dir<2;dir++) begin
        bit [4:0] index;
        index={1'(dir),4'(ep)};
        if(!synch_anchor_valid[index] && supports_synch_frame({1'(dir),3'b000,4'(ep)}))
          begin
            synch_anchor[index]=frame;
            synch_anchor_valid[index]=1;
          end
      end
    end
  endfunction

  int pending_address;
  bit [15:0] in_toggle,out_toggle,stalled;
  bit [15:0] iso_in=0,iso_out=0;
  bit [15:0] halt_in,halt_out;
  int pending_configuration,pending_halt;
  bit remote_wakeup_capable,self_powered;
  bit remote_wakeup_enabled;
  bit hub_status_wake_pending;
  longint unsigned hub_status_wake_signals;
  bit remote_wakeup_by_config[byte unsigned];
  int pending_remote_wakeup=-1;
  bit [2:0] device_test_mode,pending_device_test;
  bit fs_wakeup_busy;
  longint unsigned fs_wakeup_signals=0;

  function automatic bit can_remote_wake();
    if(!configuration) return 0;
    if(dual_speed_descriptors) begin
      bit [8:0] key;
      key={high_speed,configuration[7:0]};
      if(!speed_configuration_by_value.exists(key)) return 0;
      return speed_configuration_by_value[key].data[7][5];
    end
    if(remote_wakeup_by_config.exists(configuration))
      return remote_wakeup_by_config[configuration];
    return remote_wakeup_capable;
  endfunction
  bit pending_direction,pending_set;
  // Zero capacity selects the original observation-only OUT sink.
  int unsigned out_capacity[16],in_capacity[16];
  longint unsigned missed_ack[16],duplicate_out[16],admission_failures[16];
  longint unsigned recovered_tokens;
  bit saved_token;
  logic [31:0] saved_pid,saved_word;
  realtime saved_sop;

  function automatic bit has_in_space(input int unsigned ep,input longint unsigned n);
    if(!ep || ep>15) return 0;
    if(!in_capacity[ep]) return 1;
    if(in_queue[ep].size()>in_capacity[ep]) return 0;
    return n<=in_capacity[ep]-in_queue[ep].size();
  endfunction

  function automatic bit try_post_in(input packet response);
    packet copy;
    if(response==null) return 0;
    if(!response.id || response.id>15 || (hub_class_active() && response.id==hub_status_ep)) return 0;
    if(high_speed && !iso_in[response.id]) begin
      bit [11:0] key;
      key={device_address[6:0],response.id[3:0],1'b1};
      if(link.interrupt_shapes.exists(key)) begin
        if(response.data.size()>link.interrupt_shapes[key].mps) return 0;
        foreach(response.data[j]) if($isunknown(response.data[j]) || response.data[j]>255) return 0;
      end
    end
    if(!has_in_space(response.id,1)) begin
      admission_failures[response.id]++; return 0;
    end
    copy=new response;
    in_queue[copy.id].push_back(copy);
    return 1;
  endfunction
  packet out_queue[16][$];
  function automatic bit post_bulk_in(input int unsigned ep,mps,
      input logic [31:0] bytes[$],input bit append_zlp=0);
    packet part;
    longint unsigned needed;
    if(!ep || ep>15 || (hub_class_active() && ep==hub_status_ep) || iso_in[ep] ||
       (high_speed?mps!=512:!(mps inside {8,16,32,64}))) return 0;
    foreach(bytes[i]) if($isunknown(bytes[i]) || bytes[i]>255) return 0;
    needed=(64'(bytes.size())+mps-1)/mps;
    if(!bytes.size() || (append_zlp && bytes.size()%mps==0)) needed++;
    if(!has_in_space(ep,needed)) begin admission_failures[ep]++; return 0; end
    foreach(bytes[i]) begin
      if(i%mps==0) begin part=new(); part.id=ep; end
      part.data.push_back(bytes[i]); part.count++;
      if(part.count==mps || i+1==bytes.size()) in_queue[ep].push_back(part);
    end
    if(!bytes.size() || (append_zlp && bytes.size()%mps==0)) begin
      part=new(); part.id=ep; in_queue[ep].push_back(part);
    end
    return 1;
  endfunction
  function automatic bit full_out(input int unsigned ep);
    return out_capacity[ep]!=0 && out_queue[ep].size()>=out_capacity[ep];
  endfunction
  function automatic bit take_out(input int unsigned ep,output packet result);
    if(!ep || ep>15 || !out_queue[ep].size()) return 0;
    result=out_queue[ep].pop_front(); return 1;
  endfunction
  usb20_service_types::interface_map interfaces=new(),speed_interfaces[2];
  int pending_interface=-1;
  byte unsigned pending_alt;
  function automatic bit add_configuration(input byte unsigned idx,input logic [31:0] bytes[$]);
    packet desc;
    if(dual_speed_descriptors || configuration || descriptors.exists({8'h02,idx}) || bytes.size()<9 ||
       interfaces.loaded.exists(bytes[5])) return 0;
    if(!interfaces.install(bytes)) return 0;
    desc=new(); desc.data=bytes; desc.count=bytes.size();
    descriptors[{8'h02,idx}]=desc;
    remote_wakeup_by_config[bytes[5]]=bytes[7][5];
    return 1;
  endfunction
  function automatic bit valid_speed_device(input logic [31:0] bytes[$],input bit hs);
    if(bytes.size()!=18) return 0;
    foreach(bytes[i]) if($isunknown(bytes[i]) || bytes[i]>255) return 0;
    return bytes[0]==18 && bytes[1]==1 && {bytes[3][7:0],bytes[2][7:0]}>=16'h0200 &&
           bytes[17]!=0 && (hs?bytes[7]==64:(bytes[7] inside {8,16,32,64}));
  endfunction

  function automatic bit configure_dual_speed(input logic [31:0] fs_device[$],hs_device[$]);
    if(running || dual_speed_descriptors || interfaces.loaded.num() ||
       !valid_speed_device(fs_device,0) || !valid_speed_device(hs_device,1)) return 0;
    for(int i=8;i<=16;i++) if(fs_device[i]!=hs_device[i]) return 0;
    foreach(speed_device[i]) begin
      speed_interfaces[i]=new();
      speed_device[i]=new();
      speed_qualifier[i]=new();
      speed_config_count[i]=0;
      if(i) speed_device[i].data=hs_device;
      else speed_device[i].data=fs_device;
      speed_device[i].count=18;
    end
    foreach(speed_qualifier[i]) begin
      packet other;
      other=speed_device[1-i];
      speed_qualifier[i].data='{10,6,other.data[2],other.data[3],other.data[4],
                                other.data[5],other.data[6],other.data[7],other.data[17],0};
      speed_qualifier[i].count=10;
    end
    dual_speed_descriptors=1;
    return 1;
  endfunction

  function automatic bit add_speed_configuration(input bit hs,input byte unsigned idx,
      input logic [31:0] bytes[$]);
    packet desc;
    if(running || !dual_speed_descriptors || idx!=speed_config_count[hs] ||
       idx>=speed_device[hs].data[17] || bytes.size()<9 ||
       speed_interfaces[hs].loaded.exists(bytes[5])) return 0;
    if(!speed_interfaces[hs].install(bytes)) return 0;
    desc=new(); desc.data=bytes; desc.count=bytes.size();
    speed_configuration[{hs,idx}]=desc;
    speed_configuration_by_value[{hs,bytes[5][7:0]}]=desc;
    speed_config_count[hs]++;
    return 1;
  endfunction

  function automatic packet speed_descriptor(input byte unsigned kind,idx);
    bit [8:0] key;
    case(kind)
      1: if(!idx) return speed_device[high_speed];
      6: if(!idx) return speed_qualifier[high_speed];
      2,7: begin
        key={(kind==7 ? !high_speed : high_speed),idx};
        if(speed_configuration.exists(key)) return speed_configuration[key];
      end
      default: ;
    endcase
    return null;
  endfunction

  function automatic bit install_bos_descriptor(input logic [31:0] bytes[$]);
    usb20_chk_pkg::lpm_capability_t capability;
    packet descriptor;
    if(running || !usb20_chk_pkg::decode_lpm_bos(bytes,capability)) return 0;
    descriptor=new();
    descriptor.data=bytes;
    descriptor.count=bytes.size();
    descriptors[BOS_DESCRIPTOR_KEY]=descriptor;
    lpm_besl_enable=capability.besl;
    return 1;
  endfunction

  function automatic bit configure_lpm_bos(input logic [31:0] attributes=32'h2);
    if($isunknown(attributes) || !attributes[1]) return 0;
    return install_bos_descriptor('{5,15,12,0,1,7,16,2,
                                    32'(attributes[7:0]),32'(attributes[15:8]),
                                    32'(attributes[23:16]),32'(attributes[31:24])});
  endfunction

  function automatic bit configure_besl_bos(input int baseline=-1,deep=-1);
    logic [31:0] attributes;
    if(!(baseline inside {[-1:15]}) || !(deep inside {[-1:15]})) return 0;
    attributes=32'h6;
    if(baseline>=0) begin attributes[3]=1; attributes[11:8]=baseline[3:0]; end
    if(deep>=0) begin attributes[4]=1; attributes[15:12]=deep[3:0]; end
    return configure_lpm_bos(attributes);
  endfunction

  function automatic bit bos_available();
    packet device;
    if(dual_speed_descriptors) device=speed_device[high_speed];
    else if(descriptors.exists(16'h0100)) device=descriptors[16'h0100];
    if(device==null || !descriptors.exists(BOS_DESCRIPTOR_KEY)) return 0;
    if(device.data.size()<4 || descriptors[BOS_DESCRIPTOR_KEY]==null) return 0;
    if($isunknown({device.data[2],device.data[3]}) ||
       device.data[2]>255 || device.data[3]>255) return 0;
    return {device.data[3][7:0],device.data[2][7:0]}>=16'h0201;
  endfunction

  function automatic void select_speed_profile();
    if(!dual_speed_descriptors) return;
    interfaces=speed_interfaces[high_speed];
    max_packet=speed_device[high_speed].data[7];
  endfunction

  function automatic void update_types();
    if(interfaces.loaded.num()) {iso_in,iso_out}=interfaces.active.iso;
  endfunction
  function automatic void apply_status();
    commit_port_action();
    if(pending_hub_descriptor!=null) begin
      switch_rise_time=2ms*pending_hub_descriptor.data[5];
      descriptors[HUB_DESCRIPTOR_KEY]=pending_hub_descriptor;
      pending_hub_descriptor=null;
    end
    if(pending_device_test) begin
      device_test_mode=pending_device_test;
      pending_device_test=0;
    end
    if(pending_address>=0) begin device_address=pending_address; pending_address=-1; end
    if(pending_configuration>=0) begin
      configuration=pending_configuration; pending_configuration=-1;
      synch_anchor_valid=0;
      remote_wakeup_enabled=0;
      interfaces.configure(configuration);
      update_types();
      halt_in=0; halt_out=0; in_toggle[15:1]=0; out_toggle[15:1]=0;
      hub_status_packet.delete();
      reset_port_indicators();
      reset_hub_power();
      if(split_hub) reset_tt_on_configuration();
    end
    if(pending_interface>=0) begin
      bit [31:0] changed;
      changed=interfaces.switch_to(pending_interface,pending_alt);
      synch_anchor_valid &= ~changed;
      if(hub_status_ep && changed[16+hub_status_ep]) hub_status_packet.delete();
      pending_interface=-1;
      update_types();
      in_toggle &= ~changed[31:16]; halt_in &= ~changed[31:16];
      out_toggle &= ~changed[15:0]; halt_out &= ~changed[15:0];
      for(int i=1;i<16;i++) begin
        if(changed[16+i]) in_queue[i].delete();
        if(changed[i]) out_queue[i].delete();
      end
    end
    if(pending_remote_wakeup>=0) begin
      remote_wakeup_enabled=can_remote_wake() && pending_remote_wakeup!=0;
      pending_remote_wakeup=-1;
    end
    if(pending_halt>=0) begin
      if(pending_direction) begin
        halt_in[pending_halt]=pending_set;
        if(!pending_set) begin
          in_toggle[pending_halt]=0;
          if(pending_halt==hub_status_ep) hub_status_packet.delete();
        end
      end else begin
        halt_out[pending_halt]=pending_set;
        if(!pending_set) out_toggle[pending_halt]=0;
      end
      pending_halt=-1;
    end
  endfunction
  int unsigned host_ack_timeout=4096;
  task automatic send_packet(input int pid,input logic [31:0] bytes[$]);
    logic [31:0] unused[$],resp[$];
    int unsigned status;
    repeat(2) link.tick();
    link.transfer_block(pid,0,0,0,0,bytes,unused,resp,status);
  endtask
  task automatic chirp(input bit host,input int unsigned ticks,pairs);
    link.oe=1;
    repeat(host?pairs:1) begin
      link.dp_out=0; link.dm_out=1; repeat(ticks) link.tick();
      if(host) begin link.dp_out=1; link.dm_out=0; repeat(ticks) link.tick(); end
    end
    link.oe=0;
  endtask


  bit [7:0] hid_protocol[int],hid_idle[int];
  packet reports[int],coding[int];
  bit [15:0] line_state[int];
  logic [31:0] control_out[$];
  int class_pending=-1,expected_out,write_key;
  function automatic void class_setup(input logic[31:0] setup[$]);
    int iface,key,length;
    packet item;
    iface=setup[4]+256*setup[5]; length=setup[6]+256*setup[7];
    key=(iface<<16)|(setup[3]<<8)|setup[2];
    case({setup[0][7:0],setup[1][7:0]})
      16'ha101: if(reports.exists(key)) begin
        item=reports[key]; control=item.data;
      end else stalled[0]=1;
      16'ha102: control.push_back(hid_idle.exists((iface<<8)|setup[2])?hid_idle[(iface<<8)|setup[2]]:0);
      16'ha103: control.push_back(hid_protocol.exists(iface)?hid_protocol[iface]:1);
      16'h210a: hid_idle[(iface<<8)|setup[2]]=setup[3];
      16'h210b: hid_protocol[iface]=setup[2];
      16'h2122: line_state[iface]={setup[3][7:0],setup[2][7:0]};
      16'ha121: if(coding.exists(iface)) begin item=coding[iface]; control=item.data; end
        else control='{32'h00,32'hc2,32'h01,0,0,0,8};
      16'h2109,16'h2120: begin
        if(!length || (setup[1]==32 && length!=7)) stalled[0]=1;
        else begin
          class_pending=setup[1]; expected_out=length;
          write_key=class_pending==32?iface:key;
        end
      end
      default: stalled[0]=1;
    endcase
    while(control.size()>length) void'(control.pop_back());
  endfunction
  function automatic bit valid_hub_descriptor_update(input logic [31:0] bytes[$]);
    packet current;
    int unsigned mask_start;
    current=descriptors[HUB_DESCRIPTOR_KEY];
    if(!usb20_service_types::has_hub_descriptor_layout(bytes) ||
       bytes[2]!=hub_port_count || bytes[4]!=current.data[4] ||
       (bytes[3]&8'hfb)!=(current.data[3]&8'hfb) ||
       (!hub_switch_vbus && bytes[5]) || bytes[7][0]) return 0;
    mask_start=7+hub_port_count/8+1;
    for(int i=mask_start;i<bytes.size();i++) if(bytes[i]!=8'hff) return 0;
    return 1;
  endfunction

  function automatic void class_data(input logic [31:0] bytes[$]);
    packet item;
    foreach(bytes[j]) control_out.push_back(bytes[j]);
    if(control_out.size()>expected_out ||
       (bytes.size()<max_packet && control_out.size()<expected_out) ||
       ((class_pending inside {SET_HUB_DESCRIPTOR,SET_STRING_DESCRIPTOR}) && bytes.size()>max_packet)) begin
      stalled[0]=1; class_pending=-1;
    end else if(control_out.size()==expected_out) begin
      if(class_pending==SET_HUB_DESCRIPTOR) begin
        if(!valid_hub_descriptor_update(control_out)) stalled[0]=1;
        else begin
          pending_hub_descriptor=new();
          pending_hub_descriptor.data=control_out;
          pending_hub_descriptor.count=control_out.size();
        end
      end else if(class_pending==SET_STRING_DESCRIPTOR) begin
        if(!usb20_service_types::valid_string_descriptor(control_out)) stalled[0]=1;
        else begin
          pending_string_descriptor=new();
          pending_string_descriptor.data=control_out;
          pending_string_descriptor.count=control_out.size();
          string_status_pending=1;
        end
      end else begin
        item=new(); item.data=control_out;
        if(class_pending==32) coding[write_key]=item; else reports[write_key]=item;
      end
      class_pending=-1;
    end
  endfunction
  // Attached downstream ports use their own clocks and queues. Unattached
  // routes retain the original application-provided completion policy.
  mailbox #(packet) port_work[int];
  bit [1:0] translating[int];
  bit stream_iso[int],forward_sof[int];
  bit tt_shared=0;
  bit [127:1] tt_stopped,tt_wire_busy;
  packet tt_active[int],tt_held[int][$];
  bit [15:0] tt_clear_target;
  packet translated[int][$];
  packet partial_iso[int];
  typedef enum {PORT_ACTION_NONE, PORT_ACTION_SUSPEND, PORT_ACTION_RESUME,
                PORT_ACTION_RESET, PORT_ACTION_DISABLE, PORT_ACTION_ACK_SUSPEND,
                PORT_ACTION_ACK_RESET, PORT_ACTION_ACK_ENABLE,
                PORT_ACTION_ACK_CONNECTION, PORT_ACTION_POWER_ON, PORT_ACTION_POWER_OFF,
                PORT_ACTION_ACK_OVERCURRENT, HUB_ACTION_ACK_OVERCURRENT,
                HUB_ACTION_ACK_LOCAL_POWER, TT_ACTION_CLEAR, TT_ACTION_RESET,
                TT_ACTION_STOP, PORT_ACTION_TEST, PORT_ACTION_INDICATOR,
                PORT_ACTION_L1_RESUME, PORT_ACTION_ACK_L1} port_action_t;
  localparam int PORT_RESUME_JOB=0,PORT_L1_ENTRY_JOB=16,PORT_L1_RESUME_JOB=17;
  bit hub_lpm_enable;
  bit [127:1] port_l1,port_l1_busy,port_l1_change,port_besl_enable,port_l1_besl;
  bit [3:0] port_l1_code[128];
  wire [127:1] port_l1_full_speed_term;
  packet port_l1_job[128],lpm_control_job;
  port_action_t pending_port_action=PORT_ACTION_NONE;
  int pending_port;
  byte unsigned pending_port_selector;
  int unsigned hub_test_port;
  bit [2:0] port_test_mode[128];
  bit [1:0] port_indicator_selector[128];
  bit hub_has_indicators;
  wire [127:1] port_test_capable;
  bit [127:1] port_low_speed, port_suspended, port_resuming, port_suspend_change;
  bit [127:1] port_high_speed;
  wire [127:1] port_hs_present,port_repeater_nonidle;
  wire [127:1] repeater_request,repeater_return_driving;
  bit [127:1] repeater_blocked;
  int unsigned repeater_owner;
  longint unsigned repeater_collisions[128];
  localparam realtime HS_BIT_INTERVAL=1us/480.0,FS_BIT_INTERVAL=1us/12.0;
  realtime repeater_previous_sof,repeater_frame_period;
  bit repeater_sof_seen,repeater_timer_locked,repeater_return_cutoff,repeater_timing_hs;
  longint unsigned repeater_sof_serial;
  longint unsigned hs_babble_events[128],fs_babble_events[128];
  bit [127:1] port_resetting,port_disabled,port_reset_change,port_enable_change;
  bit [127:1] port_detect_connection,port_connected,port_connection_change;
  time recovery_until[128];
  bit hub_power_model,hub_switch_vbus=1,hub_local_power_lost,hub_local_power_change;
  bit hub_overcurrent,hub_overcurrent_change;
  bit [1:0] hub_power_mode,hub_overcurrent_mode;
  time switch_rise_time,switch_ready_at[128];
  int unsigned power_group[128],overcurrent_group[128];
  bit [127:1] port_powered='1,port_vbus='1,port_overcurrent,port_overcurrent_change;
  bit [127:1] active_switches,overcurrent_inputs,switch_faults;

  function automatic bit valid_hub_port(input int port_no);
    return port_work.exists(port_no) || (port_no>=1 && port_no<=hub_port_count);
  endfunction

  function automatic bit hub_port_power_ready(input int port_no);
    return port_powered[port_no] && (!hub_power_model ||
           (port_vbus[port_no] && (!hub_switch_vbus ||
            $time>=switch_ready_at[power_group[port_no]])));
  endfunction

  function automatic bit port_routes_paused(input int port_no);
    return hub_global_suspended() || hub_upstream_l1() || !port_powered[port_no] || port_suspended[port_no] || port_l1[port_no] ||
           port_l1_busy[port_no] || port_resuming[port_no] || port_resetting[port_no] ||
           port_disabled[port_no] || $time<recovery_until[port_no];
  endfunction

  function automatic bit configure_hub_status(input int unsigned ep,
                                               input logic [31:0] bytes[$],input bit model_power=0,
                                               input bit switch_vbus=1);
    packet descriptor;
    int unsigned count,bitmap_bytes;
    if(running || configuration || ep<1 || ep>15 ||
       !usb20_service_types::has_hub_descriptor_layout(bytes)) return 0;
    count=bytes[2];
    bitmap_bytes=count/8+1;
    if(model_power && bytes[3][1]) return 0;
    if(!switch_vbus) begin
      if(!model_power || !self_powered || bytes[5] || bytes[3][4]) return 0;
      for(int i=7+bitmap_bytes;i<bytes.size();i++) if(bytes[i]!=8'hff) return 0;
    end
    foreach(port_work[i])
      if(i>count || (model_power && !port_detect_connection[i])) return 0;
    descriptor=new();
    descriptor.data=bytes;
    descriptor.count=bytes.size();
    descriptors[HUB_DESCRIPTOR_KEY]=descriptor;
    hub_status_ep=ep;
    hub_port_count=count;
    hub_power_model=model_power;
    hub_switch_vbus=switch_vbus;
    hub_has_indicators=bytes[3][7];
    hub_power_mode=bytes[3][1:0];
    hub_overcurrent_mode=bytes[3][4:3];
    switch_rise_time=2ms*bytes[5];
    for(int i=1;i<=count;i++) begin
      power_group[i]=hub_power_mode==0?1:i;
      overcurrent_group[i]=hub_overcurrent_mode==0?1:i;
    end
    if(!hub_switch_vbus) reset_hub_power();
    hub_status_packet.delete();
    return 1;
  endfunction

  function automatic bit set_hub_port_groups(input int unsigned port_no,supply,fault);
    if(running || !hub_power_model || !valid_hub_port(port_no) ||
       !valid_hub_port(supply) || !valid_hub_port(fault) ||
       (hub_power_mode==0 && supply!=1) ||
       (hub_overcurrent_mode==0 && fault!=1)) return 0;
    power_group[port_no]=supply;
    overcurrent_group[port_no]=fault;
    return 1;
  endfunction

  function automatic void hub_class_setup(input logic [31:0] setup[$]);
    int unsigned length;
    length={setup[7][7:0],setup[6][7:0]};
    if(setup[4] || setup[5]) begin stalled[0]=1; return; end
    case({setup[0][7:0],setup[1][7:0]})
      16'ha006: begin
        if(setup[2] || setup[3]!=8'h29 || !descriptors.exists(HUB_DESCRIPTOR_KEY))
          stalled[0]=1;
        else foreach(descriptors[HUB_DESCRIPTOR_KEY].data[i])
          if(i<length) control.push_back(descriptors[HUB_DESCRIPTOR_KEY].data[i]);
      end
      16'h2007: begin
        if(!hub_descriptor_writable || !configuration || setup[2] || setup[3]!=8'h29 ||
           !descriptors.exists(HUB_DESCRIPTOR_KEY) ||
           length!=descriptors[HUB_DESCRIPTOR_KEY].data.size()) stalled[0]=1;
        else begin
          class_pending=SET_HUB_DESCRIPTOR;
          expected_out=length;
        end
      end
      16'ha000: begin
        if(setup[2] || setup[3] || length!=4) stalled[0]=1;
        else control='{32'({hub_overcurrent,hub_local_power_lost}),0,
                       32'({hub_overcurrent_change,hub_local_power_change}),0};
      end
      16'h2001: begin
        if(!hub_power_model || setup[3] || length) stalled[0]=1;
        else case(setup[2])
          0: pending_port_action=HUB_ACTION_ACK_LOCAL_POWER;
          1: pending_port_action=HUB_ACTION_ACK_OVERCURRENT;
          default: stalled[0]=1;
        endcase
      end
      default: stalled[0]=1;
    endcase
  endfunction

  function automatic void queue_port_resume(input int port_no);
    packet item;
    if(!port_powered[port_no] || !port_suspended[port_no] || port_resuming[port_no]) return;
    port_resuming[port_no]=1;
    item=new();
    item.epoch=reset_epoch;
    item.side.push_back(PORT_RESUME_JOB);
    void'(port_work[port_no].try_put(item));
  endfunction

  task automatic send_hub_status(input int unsigned ep);
    bit [127:0] bitmap;
    bit accepted;
    if(!hub_status_packet.size()) begin
      bitmap=0;
      bitmap[0]=hub_local_power_change || hub_overcurrent_change;
      for(int port_no=1;port_no<=hub_port_count;port_no++)
        bitmap[port_no]=port_connection_change[port_no] || port_suspend_change[port_no] ||
                        port_reset_change[port_no] || port_enable_change[port_no] ||
                        port_overcurrent_change[port_no] || port_l1_change[port_no];
      if(bitmap==0) begin send_packet(10,{}); return; end
      for(int i=0;i<=hub_port_count/8;i++)
        hub_status_packet.push_back(32'(bitmap[8*i+:8]));
    end
    send_packet(in_toggle[ep]?11:3,hub_status_packet);
    receive_ack(accepted);
    if(accepted) begin
      in_toggle[ep]=!in_toggle[ep];
      hub_status_packet.delete();
    end else missed_ack[ep]++;
  endtask

  function automatic bit tt_scope_matches(input int port_no,tt_index);
    return !tt_index || tt_shared || port_no==tt_index;
  endfunction

  function automatic void tt_state(input int tt_index,input int unsigned length);
    int unsigned held,active,completed,partial;
    held=0; active=0; completed=0; partial=0;
    foreach(tt_held[port_no]) if(tt_scope_matches(port_no,tt_index))
      held+=tt_held[port_no].size();
    foreach(tt_active[port_no])
      if(tt_scope_matches(port_no,tt_index) && !tt_active[port_no].cancelled) active++;
    foreach(translated[route]) if(tt_scope_matches(route>>12,tt_index))
      completed+=translated[route].size();
    foreach(partial_iso[route]) if(tt_scope_matches(route>>12,tt_index)) partial++;
    control='{0,0,0,0,1};
    for(int i=0;i<3;i++) control.push_back(32'((held>>(8*i))&255));
    for(int i=0;i<3;i++) control.push_back(32'((active>>(8*i))&255));
    for(int i=0;i<3;i++) control.push_back(32'((completed>>(8*i))&255));
    for(int i=0;i<3;i++) control.push_back(32'((partial>>(8*i))&255));
    while(control.size()>length) void'(control.pop_back());
  endfunction

  function automatic void tt_class_setup(input logic [31:0] setup[$]);
    int tt_index;
    bit [15:0] value,length;
    tt_index=setup[4];
    value={setup[3][7:0],setup[2][7:0]};
    length={setup[7][7:0],setup[6][7:0]};
    if(!split_hub || !high_speed || !configuration || setup[5] ||
       (tt_shared?tt_index!=1:!valid_hub_port(tt_index))) begin
      stalled[0]=1;
      return;
    end
    pending_port=tt_index;
    case({setup[0][7:0],setup[1][7:0]})
      16'h2308: begin
        if(length || value[14:13] || !(value[12:11] inside {0,2})) stalled[0]=1;
        else begin tt_clear_target=value; pending_port_action=TT_ACTION_CLEAR; end
      end
      16'h2309,16'h230b: begin
        if(length || value) stalled[0]=1;
        else pending_port_action=setup[1]==9?TT_ACTION_RESET:TT_ACTION_STOP;
      end
      16'ha30a: begin
        if(value || !(tt_shared?tt_stopped[1]:tt_stopped[tt_index])) stalled[0]=1;
        else tt_state(tt_index,length);
      end
      default: stalled[0]=1;
    endcase
  endfunction

  function automatic bit hub_port_test_allowed(input int port_no);
    if(!high_speed || !split_hub || !configuration || hub_test_port ||
       port_test_capable[port_no]!==1'b1 || !port_powered[port_no] ||
       port_resetting[port_no] || port_resuming[port_no]) return 0;
    for(int i=1;i<=127;i++)
      if(port_connected[i] && !port_disabled[i] && !port_suspended[i]) return 0;
    return 1;
  endfunction

  function automatic void reset_port_indicators();
    foreach(port_indicator_selector[i]) port_indicator_selector[i]=0;
  endfunction

  // 1=amber, 2=green, 3=off. Selector zero uses the automatic mapping.
  function automatic bit [1:0] hub_port_indicator(input int port_no);
    if(!hub_has_indicators || !configuration || upstream_link_suspended())
      return 3;
    if(!valid_hub_port(port_no)) return 3;
    if(port_indicator_selector[port_no]) return port_indicator_selector[port_no];
    if(port_overcurrent[port_no] || (!port_powered[port_no] && hub_overcurrent)) return 1;
    if(port_powered[port_no] && port_connected[port_no] && !port_disabled[port_no] &&
       !port_resetting[port_no] && !port_test_mode[port_no] &&
       !port_suspended[port_no] && !port_resuming[port_no]) return 2;
    return 3;
  endfunction

  function automatic bit configure_port_lpm_besl(input int port_no,input bit enable=1);
    if(running || !(port_no inside {[1:15]})) return 0;
    port_besl_enable[port_no]=enable;
    return 1;
  endfunction

  function automatic void start_port_lpm(input logic [31:0] setup[$]);
    int port_no;
    packet item;
    port_no=setup[4][3:0];
    if(!hub_lpm_enable || !configuration || !valid_hub_port(port_no) ||
       setup[2]!=10 || setup[3] || setup[6]!=1 || setup[7]) begin
      stalled[0]=1;
      return;
    end
    if(port_l1[port_no]) begin control='{0}; return; end
    if(!port_work.exists(port_no) || !port_connected[port_no] ||
       !hub_port_power_ready(port_no) ||
       port_routes_paused(port_no) || tt_active.exists(port_no) || tt_wire_busy[port_no]) begin
      control='{32'h11};
      return;
    end
    item=new();
    item.epoch=reset_epoch;
    item.address=setup[5][6:0];
    item.meta={26'b0,port_besl_enable[port_no],setup[5][7],setup[4][7:4]};
    item.side.push_back(PORT_L1_ENTRY_JOB);
    if(!port_work[port_no].try_put(item)) begin control='{32'h11}; return; end
    port_l1_busy[port_no]=1;
    port_l1_job[port_no]=item; lpm_control_job=item;
  endfunction

  function automatic void cancel_port_lpm(input int port_no);
    packet item;
    item=port_l1_job[port_no];
    if(item!=null) begin
      item.cancelled=1;
      item.code=32'h11; item.count=1;
    end
    port_l1_job[port_no]=null;
    port_l1[port_no]=0; port_l1_busy[port_no]=0; port_l1_change[port_no]=0;
    port_l1_besl[port_no]=0; port_l1_code[port_no]=0;
  endfunction

  function automatic void queue_port_lpm_resume(input int port_no,input bit [3:0] hird);
    packet item;
    if(!port_l1[port_no] || port_resuming[port_no] || !port_work.exists(port_no)) return;
    item=new();
    item.epoch=reset_epoch; item.meta=hird;
    item.side.push_back(PORT_L1_RESUME_JOB);
    if(port_work[port_no].try_put(item)) port_resuming[port_no]=1;
  endfunction

  function automatic void port_class_setup(input logic [31:0] setup[$]);
    int port_no;
    bit [15:0] status_word,change_word;
    port_no=setup[4];
    if(hub_test_port && {setup[0][7:0],setup[1][7:0]}!=16'ha300) begin
      stalled[0]=1;
      return;
    end
    if({setup[0][7:0],setup[1][7:0]}==16'ha30c) begin start_port_lpm(setup); return; end
    if({setup[0][7:0],setup[1][7:0]}==16'h2301 && setup[2]==10) begin
      port_no=setup[4][3:0];
      if(!hub_lpm_enable || !valid_hub_port(port_no) || setup[3] || setup[5] ||
         setup[6] || setup[7]) stalled[0]=1;
      else if(port_l1[port_no] && port_l1_besl[port_no] &&
              setup[4][7:4]!=port_l1_code[port_no]) stalled[0]=1;
      else begin
        pending_port=port_no;
        pending_port_selector=setup[4][7:4];
        pending_port_action=PORT_ACTION_L1_RESUME;
      end
      return;
    end
    if(setup[1] inside {8,9,10,11}) begin tt_class_setup(setup); return; end
    if(!valid_hub_port(port_no) || setup[3] || setup[7] ||
       (setup[5] && !(setup[2] inside {21,22}))) begin
      stalled[0]=1;
      return;
    end
    case({setup[0][7:0],setup[1][7:0]})
      16'ha300: begin
        if(setup[2] || setup[5] || setup[6]!=4) begin stalled[0]=1; return; end
        status_word=0;
        status_word[3]=port_overcurrent[port_no];
        status_word[8]=port_powered[port_no];
        status_word[0]=port_connected[port_no];
        status_word[1]=port_connected[port_no] && !port_disabled[port_no] &&
                       !port_resetting[port_no];
        status_word[2]=port_suspended[port_no];
        status_word[4]=port_resetting[port_no];
        status_word[9]=port_connected[port_no] && port_low_speed[port_no];
        if(port_test_mode[port_no]==5) begin
          status_word[0]=port_hs_present[port_no]===1'b1;
          status_word[1]=1;
          status_word[9]=0;
        end
        status_word[10]=status_word[1] && (port_high_speed[port_no] || port_test_mode[port_no]==5);
        status_word[11]=port_test_mode[port_no]!=0;
        status_word[12]=hub_has_indicators && port_indicator_selector[port_no]!=0;
        status_word[5]=port_l1[port_no];
        change_word=0;
        change_word[0]=port_connection_change[port_no];
        change_word[1]=port_enable_change[port_no];
        change_word[2]=port_suspend_change[port_no];
        change_word[3]=port_overcurrent_change[port_no];
        change_word[4]=port_reset_change[port_no];
        change_word[5]=port_l1_change[port_no];
        control='{32'(status_word[7:0]),32'(status_word[15:8]),
                  32'(change_word[7:0]),32'(change_word[15:8])};
      end
      16'h2303,16'h2301: begin
        if(setup[6]) begin stalled[0]=1; return; end
        pending_port=port_no;
        case({setup[1][7:0],setup[2][7:0]})
          16'h0302: pending_port_action=PORT_ACTION_SUSPEND;
          16'h0102: pending_port_action=PORT_ACTION_RESUME;
          16'h0304: pending_port_action=PORT_ACTION_RESET;
          16'h0315: begin
            if(!(setup[5] inside {[1:5]}) || !hub_port_test_allowed(port_no)) stalled[0]=1;
            else begin
              pending_port_selector=setup[5][7:0];
              pending_port_action=PORT_ACTION_TEST;
            end
          end
          16'h0316,16'h0116: begin
            if(!configuration || !hub_has_indicators ||
               (setup[1]==1?setup[5]!=0:setup[5]>3)) stalled[0]=1;
            else begin
              pending_port_selector=setup[1]==1?0:setup[5][7:0];
              pending_port_action=PORT_ACTION_INDICATOR;
            end
          end
          16'h0101: pending_port_action=PORT_ACTION_DISABLE;
          16'h0110: pending_port_action=PORT_ACTION_ACK_CONNECTION;
          16'h0111: pending_port_action=PORT_ACTION_ACK_ENABLE;
          16'h0112: pending_port_action=PORT_ACTION_ACK_SUSPEND;
          16'h0114: pending_port_action=PORT_ACTION_ACK_RESET;
          16'h0117: if(hub_lpm_enable) pending_port_action=PORT_ACTION_ACK_L1;
                    else stalled[0]=1;
          16'h0308,16'h0108,16'h0113: begin
            if(!hub_power_model || !configuration) stalled[0]=1;
            else case(setup[2])
              8'd19: pending_port_action=PORT_ACTION_ACK_OVERCURRENT;
              default: pending_port_action=setup[1]==3?PORT_ACTION_POWER_ON:PORT_ACTION_POWER_OFF;
            endcase
          end
          default: stalled[0]=1;
        endcase
      end
      default: stalled[0]=1;
    endcase
  endfunction

  function automatic bit tt_target_matches(input int route,input bit [1:0] et,
                                              input bit clear_only);
    return !clear_only || (route[11:0]=={tt_clear_target[10:0],tt_clear_target[15]} &&
                           et==tt_clear_target[12:11]);
  endfunction

  function automatic void cancel_tt_packet(input packet item);
    item.cancelled=1;
    if(item.stream!=null) item.stream.failed=1;
  endfunction

  function automatic void apply_tt_action(input int tt_index,input port_action_t action);
    packet item,retain[$];
    bit stop_only,clear_only;
    stop_only=action==TT_ACTION_STOP;
    clear_only=action==TT_ACTION_CLEAR;
    for(int port_no=1;port_no<=127;port_no++) begin
      if(!tt_scope_matches(port_no,tt_index)) continue;
      if(!clear_only) tt_stopped[port_no]=stop_only;
      if(!stop_only && tt_active.exists(port_no) &&
         tt_target_matches(tt_active[port_no].id,tt_active[port_no].meta[18:17],clear_only))
        cancel_tt_packet(tt_active[port_no]);
      if(port_work.exists(port_no)) begin
        while(port_work[port_no].try_get(item)) begin
          if(!(item.side[0] inside {1,9,13}) ||
             !tt_target_matches(item.id,item.meta[18:17],clear_only)) retain.push_back(item);
          else if(stop_only) tt_held[port_no].push_back(item);
          else cancel_tt_packet(item);
        end
        while(retain.size()) void'(port_work[port_no].try_put(retain.pop_front()));
      end
      if(!stop_only && tt_held.exists(port_no)) begin
        for(int j=tt_held[port_no].size()-1;j>=0;j--)
          if(tt_target_matches(tt_held[port_no][j].id,tt_held[port_no][j].meta[18:17],clear_only)) begin
            cancel_tt_packet(tt_held[port_no][j]);
            tt_held[port_no].delete(j);
          end
        if(!tt_held[port_no].size()) tt_held.delete(port_no);
      end
    end
    if(stop_only) return;
    foreach(translating[route])
      if(tt_scope_matches(route>>12,tt_index) &&
         tt_target_matches(route,translating[route],clear_only)) translating.delete(route);
    foreach(translated[route]) if(tt_scope_matches(route>>12,tt_index)) begin
      for(int j=translated[route].size()-1;j>=0;j--)
        if(tt_target_matches(route,translated[route][j].meta[18:17],clear_only)) begin
          cancel_tt_packet(translated[route][j]);
          translated[route].delete(j);
        end
      if(!translated[route].size()) translated.delete(route);
    end
    if(!clear_only) foreach(partial_iso[route]) if(tt_scope_matches(route>>12,tt_index)) begin
      cancel_tt_packet(partial_iso[route]);
      partial_iso.delete(route);
    end
  endfunction

  function automatic void reset_tt_on_configuration();
    apply_tt_action(0,TT_ACTION_RESET);
  endfunction

  function automatic void discard_port_work(input int port_no);
    packet item;
    if(!port_work.exists(port_no)) return;
    if(tt_active.exists(port_no)) cancel_tt_packet(tt_active[port_no]);
    if(tt_held.exists(port_no)) tt_held.delete(port_no);
    while(port_work[port_no].try_get(item)) begin end
    foreach(partial_iso[key]) if((key>>12)==port_no) begin
      if(partial_iso[key].stream!=null) partial_iso[key].stream.failed=1;
      partial_iso.delete(key);
    end
    foreach(translated[key]) if((key>>12)==port_no) translated.delete(key);
    foreach(translating[key]) if((key>>12)==port_no) translating.delete(key);
  endfunction

  function automatic void note_hub_status_change();
    if(hub_global_suspended() && remote_wakeup_enabled) hub_status_wake_pending=1;
    if(hub_upstream_l1() && !lpm_recovering && lpm_accepted.remote_wake)
      hub_l1_wake_pending=1;
  endfunction

  function automatic void update_port_connection(input int port_no,
                                                  input bit connected,slow);
    if(!port_powered[port_no] || port_connected[port_no]==connected) return;
    port_connected[port_no]=connected;
    port_connection_change[port_no]=1;
    note_hub_status_change();
    port_disabled[port_no]=1;
    port_resetting[port_no]=0;
    port_suspended[port_no]=0;
    port_resuming[port_no]=0;
    recovery_until[port_no]=0;
    port_high_speed[port_no]=0;
    cancel_port_lpm(port_no);
    if(connected) port_low_speed[port_no]=slow;
    discard_port_work(port_no);
  endfunction

  function automatic void power_down_port(input int port_no);
    port_powered[port_no]=0;
    cancel_port_lpm(port_no);
    if(hub_test_port==port_no) hub_test_port=0;
    port_test_mode[port_no]=0;
    port_high_speed[port_no]=0;
    port_connected[port_no]=0;
    port_connection_change[port_no]=0;
    port_disabled[port_no]=1;
    port_enable_change[port_no]=0;
    port_resetting[port_no]=0;
    port_reset_change[port_no]=0;
    port_resuming[port_no]=0;
    port_suspended[port_no]=0;
    port_suspend_change[port_no]=0;
    recovery_until[port_no]=0;
    discard_port_work(port_no);
  endfunction

  function automatic void update_hub_switches();
    bit [127:1] requested;
    if(!hub_switch_vbus) begin
      for(int i=1;i<=hub_port_count;i++)
        port_vbus[i]=!hub_local_power_lost && !overcurrent_inputs[overcurrent_group[i]];
      active_switches='0;
      return;
    end
    requested=0;
    for(int i=1;i<=hub_port_count;i++)
      if(port_powered[i]) requested[power_group[i]]=1;
    requested &= ~switch_faults;
    for(int i=1;i<=hub_port_count;i++) begin
      if(requested[i] && !active_switches[i]) switch_ready_at[i]=$time+switch_rise_time;
      port_vbus[i]=requested[power_group[i]];
    end
    active_switches=requested;
  endfunction

  function automatic void reset_hub_power();
    if(!hub_power_model) return;
    for(int i=1;i<=hub_port_count;i++) power_down_port(i);
    port_overcurrent_change='0;
    hub_overcurrent_change=0;
    hub_local_power_change=0;
    update_hub_switches();
  endfunction

  function automatic bit set_hub_local_power_lost(input bit lost);
    if(!hub_power_model || !self_powered || (!configuration && (hub_switch_vbus || !running))) return 0;
    if(hub_local_power_lost==lost) return 1;
    hub_local_power_lost=lost;
    if(configuration) begin
      hub_local_power_change=1;
      note_hub_status_change();
    end
    if(lost)
      for(int i=1;i<=hub_port_count;i++) power_down_port(i);
    update_hub_switches();
    return 1;
  endfunction

  function automatic bit set_hub_overcurrent(input int unsigned port_no,input bit active);
    bit fault,changed;
    int unsigned group;
    if(!hub_power_model || (!configuration && (hub_switch_vbus || !running)) || hub_overcurrent_mode[1]) return 0;
    if(hub_overcurrent_mode==0) begin
      if(port_no!=0) return 0;
      group=1;
    end else begin
      if(port_no<1 || port_no>hub_port_count) return 0;
      group=overcurrent_group[port_no];
    end
    overcurrent_inputs[group]=active;
    switch_faults='0;
    if(hub_switch_vbus)
      for(int i=1;i<=hub_port_count;i++)
        if(overcurrent_inputs[overcurrent_group[i]]) switch_faults[power_group[i]]=1;
    for(int i=1;i<=hub_port_count;i++) begin
      fault=hub_switch_vbus ? switch_faults[power_group[i]] : overcurrent_inputs[overcurrent_group[i]];
      if(configuration && hub_overcurrent_mode==1 && port_overcurrent[i]!=fault) begin
        port_overcurrent_change[i]=1;
        changed=1;
      end
      port_overcurrent[i]=hub_overcurrent_mode==1 && fault;
      if(fault) power_down_port(i);
    end
    if(configuration && hub_overcurrent_mode==0 && hub_overcurrent!=active) begin
      hub_overcurrent_change=1;
      changed=1;
    end
    hub_overcurrent=hub_overcurrent_mode==0 && active;
    update_hub_switches();
    if(changed) note_hub_status_change();
    return 1;
  endfunction

  function automatic void commit_port_action();
    int port_no;
    port_no=pending_port;
    case(pending_port_action)
      PORT_ACTION_TEST: if(hub_port_test_allowed(port_no)) begin
        cancel_port_lpm(port_no);
        hub_test_port=port_no;
        port_disabled[port_no]=1;
        port_suspended[port_no]=0;
        discard_port_work(port_no);
        port_test_mode[port_no]=pending_port_selector[2:0];
      end
      PORT_ACTION_INDICATOR: port_indicator_selector[port_no]=pending_port_selector[1:0];
      PORT_ACTION_SUSPEND: if(port_connected[port_no] && !port_routes_paused(port_no)) begin
        port_suspended[port_no]=1;
        discard_port_work(port_no);
      end
      PORT_ACTION_RESUME: queue_port_resume(port_no);
      PORT_ACTION_L1_RESUME: queue_port_lpm_resume(port_no,pending_port_selector[3:0]);
      PORT_ACTION_ACK_L1: port_l1_change[port_no]=0;
      PORT_ACTION_RESET,PORT_ACTION_DISABLE: if(port_connected[port_no]) begin
        cancel_port_lpm(port_no);
        port_resetting[port_no]=pending_port_action==PORT_ACTION_RESET;
        port_disabled[port_no]=1;
        port_suspended[port_no]=0;
        port_resuming[port_no]=0;
        recovery_until[port_no]=0;
        discard_port_work(port_no);
      end
      PORT_ACTION_POWER_ON: if(!hub_local_power_lost &&
          !(hub_switch_vbus ? switch_faults[power_group[port_no]] :
                              overcurrent_inputs[overcurrent_group[port_no]])) begin
        port_powered[port_no]=1;
        port_indicator_selector[port_no]=0;
        update_hub_switches();
      end
      PORT_ACTION_POWER_OFF: begin
        power_down_port(port_no);
        update_hub_switches();
      end
      PORT_ACTION_ACK_OVERCURRENT: port_overcurrent_change[port_no]=0;
      HUB_ACTION_ACK_OVERCURRENT: hub_overcurrent_change=0;
      HUB_ACTION_ACK_LOCAL_POWER: hub_local_power_change=0;
      TT_ACTION_CLEAR,TT_ACTION_RESET,TT_ACTION_STOP:
        apply_tt_action(port_no,pending_port_action);
      PORT_ACTION_ACK_CONNECTION: port_connection_change[port_no]=0;
      PORT_ACTION_ACK_ENABLE: port_enable_change[port_no]=0;
      PORT_ACTION_ACK_SUSPEND: port_suspend_change[port_no]=0;
      PORT_ACTION_ACK_RESET: port_reset_change[port_no]=0;
      default: ;
    endcase
    pending_port_action=PORT_ACTION_NONE;
  endfunction

  bit frame_seen;
  longint unsigned sof_generation;
  function automatic void record_repeater_sof(input realtime sop);
    realtime period,minimum,maximum;
    period=sop-repeater_previous_sof;
    minimum=high_speed?59904*HS_BIT_INTERVAL:11958*FS_BIT_INTERVAL;
    maximum=high_speed?60096*HS_BIT_INTERVAL:12042*FS_BIT_INTERVAL;
    repeater_timer_locked=repeater_sof_seen && repeater_timing_hs==high_speed &&
                          period>=minimum && period<=maximum;
    repeater_timing_hs=high_speed;
    if(repeater_timer_locked) repeater_frame_period=period;
    repeater_previous_sof=sop;
    repeater_sof_seen=1;
    repeater_return_cutoff=0;
    repeater_sof_serial++;
  endfunction

  task automatic accept_sof(input bit [10:0] frame,input realtime sop);
    packet marker;
    record_repeater_sof(sop);
    if(frame_seen && frame_number==frame) return;
    frame_seen=1; frame_number=frame; sof_generation++;
    foreach(port_work[port_no]) begin
      if(!forward_sof.exists(port_no) || !forward_sof[port_no] ||
         port_suspended[port_no] || port_l1[port_no] || port_l1_busy[port_no] ||
         port_resetting[port_no] ||
         port_disabled[port_no] || port_high_speed[port_no] ||
         (!high_speed && !port_low_speed[port_no])) continue;
      marker=new(); marker.side.push_back(5); marker.address=frame;
      marker.epoch=reset_epoch; marker.ticket=sof_generation;
      port_work[port_no].put(marker);
    end
  endtask
  function automatic void attach_port(input int port_no,input bit detect_connection=0);
    if(port_no<1 || port_no>127 || port_work.exists(port_no) ||
       (hub_port_count && port_no>hub_port_count) || (hub_power_model && !detect_connection))
      $fatal(1,"Invalid or duplicate USB translator port");
    port_work[port_no]=new();
    port_detect_connection[port_no]=detect_connection;
    port_connected[port_no]=!detect_connection;
    port_disabled[port_no]=detect_connection;
  endfunction
  function automatic int route_key(input int port_no,addr,ep,input bit rd);
    return (port_no<<12)|(addr<<5)|(ep<<1)|rd;
  endfunction
  task automatic stream_completion(input int route,input packet r);
    logic [31:0] segment[$];
    int n;
    bit last;
    if(r.stream.failed) begin
      void'(translated[route].pop_front());
      send_packet(12,{}); return;
    end
    n=r.stream.octets.size()-r.stream.consumed;
    if(!n && !r.stream.sealed) begin send_packet(6,{}); return; end
    last=r.stream.sealed && n<=188;
    if(n>188) n=188;
    repeat(n) begin
      segment.push_back(r.stream.octets[r.stream.consumed]);
      r.stream.consumed++;
    end
    if(last) void'(translated[route].pop_front());
    send_packet(last?3:15,segment);
  endtask
  // A missing DATA or handshake can leave the next transaction's token
  // in the receive slot. Preserve only a fully decoded token with good CRC.
  function automatic void save_token(input logic [31:0] words[$],info[$],input int unsigned rc);
    if(rc || words.size()!=1 || !info.size()) return;
    if(!(info[0] inside {0,1,4,5,8,9,13})) return;
    saved_word=words[0]; saved_sop=link.last_packet_sop; saved_pid=info[0]; saved_token=1;
    recovered_tokens++;
  endfunction

  task automatic receive_ack(output bit accepted);
    logic [31:0] words[$],info[$];
    logic [1:0] idle_level;
    int unsigned rc;
    bit started,done;
    idle_level=high_speed?2'b00:2'b10;
    accepted=0; rc=1;
    // The ACK deadline limits waiting for SOP. Once a frame starts the
    // packet engine's own watchdog bounds completion, including a new SOF.
    fork begin
      fork
        begin link.capture_frame(words,info,rc); done=1; end
        begin
          wait({dp_in,dm_in}===idle_level);
          wait({dp_in,dm_in}!==idle_level);
          started=1;
          wait(done);
        end
        begin
          repeat(host_ack_timeout) link.tick();
          if(started) wait(done);
        end
      join_any
      disable fork;
    end join
    if(!done) return;
    accepted=!rc && info.size() && info[0]==2;
    if(!accepted) save_token(words,info,rc);
  endtask

  task automatic split_service(input logic [18:0] token);
    packet q,r;
    int route,ep,addr,port_no,et,pid,rc,n;
    logic [31:0] bytes[$],info[$],segment[$];
    bit complete,rd;
    if(token[6:0]!=hub_address || token[14:8]==0) return;
    port_no=token[14:8]; complete=token[7]; et=token[18:17];
    link.capture_frame(bytes,info,rc);
    if(rc || !bytes.size() || !info.size() || !(info[0] inside {1,9,13})) begin
      save_token(bytes,info,rc); return;
    end
    pid=info[0]; rd=pid==9; addr=bytes[0][6:0]; ep=bytes[0][10:7];
    route=route_key(port_no,addr,ep,rd);
    if(tt_stopped[port_no] || port_high_speed[port_no] ||
       (port_work.exists(port_no) && port_routes_paused(port_no))) begin
      if(complete) send_packet(6,{});
      else if(!rd) begin
        link.capture_frame(bytes,info,rc);
        if(rc || !info.size() || !(info[0] inside {3,11})) save_token(bytes,info,rc);
      end
      return;
    end
    if(complete) begin
      if(!translated.exists(route) || !translated[route].size()) begin send_packet(6,{}); return; end
      r=translated[route][0];
      if(r.delay_cycles) begin r.delay_cycles--; send_packet(6,{}); return; end
      if(port_work.exists(port_no) && (r.meta[18:17]!=et || r.side[0]!=pid)) begin
        send_packet(6,{}); return;
      end
      if(r.stream!=null && et==1 && rd) begin
        stream_completion(route,r); return;
      end
      if(r.code inside {2,6,10,12,14}) begin
        send_packet(r.code,{}); void'(translated[route].pop_front()); return;
      end
      if(rd) begin
        n=et==1 && r.data.size()>188?188:r.data.size();
        repeat(n) segment.push_back(r.data.pop_front());
        send_packet(r.data.size()?15:r.code==11?11:3,segment);
        if(r.data.size()) return;
      end else send_packet(2,{});
      void'(translated[route].pop_front()); return;
    end
    q=new(); q.id=route; q.address=addr; q.meta=token; q.write=!rd;
    q.side.push_back(pid);
    if(!rd) begin
      link.capture_frame(bytes,info,rc);
      if(rc || !info.size() || !(info[0] inside {3,11})) begin
        save_token(bytes,info,rc); return;
      end
      q.side.push_back(info[0]); q.data=bytes;
      if(et==1) begin
        bit streaming;
        streaming=stream_iso.exists(port_no) && stream_iso[port_no];
        if(token[15] && partial_iso.exists(route)) begin
          if(partial_iso[route].stream!=null) partial_iso[route].stream.failed=1;
          partial_iso.delete(route);
        end
        if(pid!=1 || info[0]!=3 || bytes.size()>188 || (!token[16] && bytes.size()!=188)) begin
          if(partial_iso.exists(route) && partial_iso[route].stream!=null)
            partial_iso[route].stream.failed=1;
          partial_iso.delete(route); return;
        end
        if(token[15]) begin
          if(streaming) q.stream=new();
          partial_iso[route]=q;
        end else if(partial_iso.exists(route)) begin
          q=partial_iso[route];
          if(q.data.size()+bytes.size()>1023 || (q.stream!=null && q.stream.failed)) begin
            if(q.stream!=null) q.stream.failed=1;
            partial_iso.delete(route); return;
          end
          foreach(bytes[k]) q.data.push_back(bytes[k]);
        end else return;
        if(streaming) begin
          foreach(bytes[k]) q.stream.octets.push_back(bytes[k][7:0]);
          q.stream.sealed=token[16];
          if(token[15]) begin
            packet work_item;
            work_item=new q; work_item.epoch=reset_epoch;
            port_work[port_no].put(work_item);
          end
        end
        if(!token[16]) return;
        partial_iso.delete(route);
        if(streaming) begin
          q.count=q.data.size(); q.stream=null; notify_request(q); return;
        end
      end
    end
    q.count=q.data.size();
    if(port_work.exists(port_no)) begin
      packet work_item;
      if(!(et==1 && !rd)) begin
        if(translating.exists(route) || (translated.exists(route) && translated[route].size())) begin
          if(et inside {0,2}) send_packet(10,{});
          return;
        end
        translating[route]=et[1:0];
      end
      work_item=new q; work_item.epoch=reset_epoch;
      port_work[port_no].put(work_item);
    end
    notify_request(q);
    if(et inside {0,2}) send_packet(2,{});
  endtask
  // A queue entry represents one microframe, including all its transactions.
  int unsigned iso_sent[16],iso_parts[16];
  bit [15:0] iso_sent_last,iso_received_last;
  logic [31:0] iso_pending[16][$];
  longint unsigned iso_errors[16];
  function automatic void iso_boundary(input bit drop_started);
    for(int i=1;i<16;i++) begin
      if(iso_sent[i] && drop_started) begin
        if(in_queue[i].size()) void'(in_queue[i].pop_front());
        iso_errors[i]++;
      end
      if(iso_parts[i]) iso_errors[i]++;
      iso_pending[i].delete(); iso_sent[i]=0; iso_parts[i]=0;
    end
    iso_sent_last=0; iso_received_last=0;
  endfunction

  task automatic send_iso_group(input int unsigned ep,mps,maximum);
    logic [31:0] chunk[$];
    int unsigned n,total,idx;
    idx=iso_sent[ep];
    if(iso_sent_last[ep]) begin iso_errors[ep]++; return; end
    if(!in_queue[ep].size()) begin
      iso_sent_last[ep]=1; send_packet(3,{}); return;
    end
    n=in_queue[ep][0].data.size();
    if(!idx) begin
      bit bad;
      bad=n>mps*maximum;
      for(int j=0;j<n && !bad;j++)
        if($isunknown(in_queue[ep][0].data[j]) || in_queue[ep][0].data[j]>255) bad=1;
      if(bad) begin
        iso_errors[ep]++; iso_sent_last[ep]=1;
        void'(in_queue[ep].pop_front()); return;
      end
    end
    total=n?(n+mps-1)/mps:1;
    for(int j=idx*mps;j<(idx+1)*mps && j<n;j++) chunk.push_back(in_queue[ep][0].data[j]);
    send_packet(link.iso_data_pid(total-idx),chunk);
    if(idx+1==total) begin
      void'(in_queue[ep].pop_front()); iso_sent_last[ep]=1; iso_sent[ep]=0;
    end else iso_sent[ep]++;
  endtask

  task automatic receive_iso_group(input packet q,input int unsigned data_pid,mps,maximum,
      input logic [31:0] payload[$]);
    int unsigned ep,n;
    ep=q.id; n=iso_parts[ep]+1;
    if(iso_received_last[ep] || n>maximum || payload.size()>mps ||
       (data_pid==15 ? (n>=maximum || payload.size()!=mps) : data_pid!=link.iso_data_pid(n))) begin
      iso_errors[ep]++; iso_received_last[ep]=1;
      iso_pending[ep].delete(); iso_parts[ep]=0; return;
    end
    foreach(payload[j]) iso_pending[ep].push_back(payload[j]);
    if(data_pid==15) begin iso_parts[ep]=n; return; end
    q.data=iso_pending[ep]; q.count=n; q.code=data_pid;
    iso_pending[ep].delete(); iso_parts[ep]=0; iso_received_last[ep]=1;
    notify_request(q);
  endtask

  task automatic idle();

    packet stale;
    lpm_entry_pending=0; lpm_duplicate_window=0; lpm_asleep=0; lpm_hs_eor=0;
    lpm_wake_busy=0; lpm_bus_reset=0; lpm_accepted='0; lpm_accepted_ep=0;
    lpm_ls_retry_rx=0; lpm_ls_retry_until=0;
    lpm_device_wake=0; lpm_resume_service_at=0;
    lpm_recovering=0; lpm_eor_serial=0; hub_l1_wake_pending=0;
    lpm_entries=0; lpm_resumes=0; lpm_wake_signals=0;
    iso_boundary(1);
    saved_token=0; frame_seen=0; translating.delete();
    synch_anchor_valid=0; synch_sof_seen=0; synch_last_frame=0;
    repeater_sof_seen=0; repeater_timer_locked=0; repeater_return_cutoff=0;
    fs_pre_active=0; fs_pre_payload=0;
    fs_eof_eop_oe=0; fs_eof_eop_j=0;
    foreach(hs_babble_events[i]) begin
      hs_babble_events[i]=0;
      fs_babble_events[i]=0;
    end
    tt_stopped='0; tt_wire_busy='0; tt_active.delete(); tt_held.delete();
    pending_port_action=PORT_ACTION_NONE;
    device_test_mode=0; pending_device_test=0;
    hub_test_port=0;
    foreach(port_test_mode[i]) begin port_test_mode[i]=0; port_indicator_selector[i]=0; end
    hub_status_packet.delete();
    port_suspended='0; port_resuming='0; port_suspend_change='0;
    foreach(port_l1_job[i]) if(i) cancel_port_lpm(i);
    lpm_control_job=null;
    port_resetting='0; port_reset_change='0; port_enable_change='0;
    port_connected='0; port_connection_change='0; port_high_speed='0;
    port_disabled=port_detect_connection;
    foreach(port_work[i]) port_connected[i]=!port_detect_connection[i];
    if(hub_switch_vbus || rst_n!==1) begin
      overcurrent_inputs='0; switch_faults='0; port_overcurrent='0;
      hub_overcurrent=0; hub_local_power_lost=0;
    end
    reset_hub_power();
    foreach(recovery_until[i]) recovery_until[i]=0;
    foreach(port_work[i]) while(port_work[i].try_get(stale)) begin end
    control_out.delete(); class_pending=-1; pending_hub_descriptor=null;
    pending_string_descriptor=null; string_status_pending=0;
    translated.delete(); partial_iso.delete();
    pending_interface=-1;
    if(dual_speed_descriptors)
      foreach(speed_interfaces[i]) speed_interfaces[i].configure(0);
    select_speed_profile();
    interfaces.configure(0); update_types();
    pending_configuration=-1; pending_halt=-1; halt_in=0; halt_out=0;
    pending_remote_wakeup=-1; remote_wakeup_enabled=0; fs_wakeup_busy=0;
    clear_hub_status_wake();
    hid_idle.delete(); hid_protocol.delete(); line_state.delete();
    link.idle(); device_address=0; pending_address=-1; configuration=0; in_toggle=0; out_toggle=0; control.delete(); stalled=0;
  endtask

  // OUT endpoint admission policy for the high-speed PING protocol.
  bit [15:0] ping_busy=0;
  task automatic handle_fs_pre();
    fs_pre_active=1;
    fork begin
      fork
        begin
          wait({dp_in,dm_in}===2'b10);
          wait({dp_in,dm_in}===2'b01);
          fs_pre_payload=1;
          wait({dp_in,dm_in}===2'b00);
          wait({dp_in,dm_in}===2'b10);
        end
        #150us;
      join_any
      disable fork;
    end join
    fs_pre_payload=0;
    fs_pre_active=0;
  endtask

  function automatic bit hub_upstream_l1();
    return hub_lpm_enable && hub_class_active() && (lpm_entry_pending || lpm_asleep);
  endfunction

  function automatic bit upstream_lpm_enabled();
    return lpm_enable && (!hub_class_active() || hub_lpm_enable);
  endfunction

  function automatic bit hub_l1_admissible();
    foreach(port_work[i]) begin
      if(port_resuming[i] || port_l1_busy[i] || tt_wire_busy[i]) return 0;
      if(port_powered[i] && port_connected[i] && !port_disabled[i] &&
         !port_l1[i] && !port_suspended[i]) return 0;
    end
    return 1;
  endfunction

  task automatic respond_lpm(input logic [31:0] prefix,input realtime prefix_sop);
    import usb20_chk_pkg::*;
    logic [31:0] payload[$],info[$];
    int unsigned rc,gap_ticks;
    bit [3:0] reply_pid;
    lpm_attributes_t attributes;
    gap_ticks=high_speed?LPM_HS_RESPONSE_TICKS:LPM_FS_RESPONSE_TICKS;
    lpm_duplicate_window=lpm_entry_pending || lpm_asleep;
    link.capture_frame(payload,info,rc,gap_ticks+96,gap_ticks,1,1);
    if(!rc && info.size()==2 && info[0]==LPM_SUBPID && info[1]==1 && payload.size()==1 &&
       prefix[6:0]==device_address && prefix[10:7]==0) begin
      attributes=lpm_attributes_t'(payload[0][10:0]);
      if(lpm_asleep) begin
        if(!lpm_low_speed || !lpm_ls_retry_rx || prefix_sop>lpm_ls_retry_until ||
           attributes!==lpm_accepted || prefix[10:7]!=lpm_accepted_ep) begin
          lpm_duplicate_window=0;
          return;
        end
        reply_pid=2;
      end else if(attributes.link_state!=4'd1) reply_pid=14;
      else if(lpm_entry_pending)
        reply_pid=(attributes===lpm_accepted && prefix[10:7]==lpm_accepted_ep)?2:6;
      else reply_pid=(lpm_busy || (hub_class_active() && !hub_l1_admissible()))?6:2;
      repeat(high_speed?8:2) link.tick();
      link.emit_packet_pid(reply_pid);
      link.finish_packet(0);
      if(reply_pid==2) begin
        lpm_accepted=attributes;
        lpm_accepted_ep=prefix[10:7];
        if(lpm_low_speed) begin
          lpm_ls_retry_until=$realtime+LPM_LS_RETRY_START;
          lpm_ls_retry_rx=1;
        end
        if(lpm_asleep) lpm_entered_at=$realtime+9us;
        else begin
          lpm_enter_at=$realtime+9us;
          lpm_entry_pending=1;
        end
      end
    end else if(!lpm_asleep) save_token(payload,info,rc);
    lpm_duplicate_window=0;
  endtask

  task automatic respond();
    packet q,r;
    logic [31:0] payload[$],info[$];
    int unsigned rc,ep,pid;
    bit [11:0] interrupt_key;
    bit periodic_out;
    realtime sop;
    if(dual_speed_descriptors && interfaces!=speed_interfaces[high_speed]) begin
      select_speed_profile();
      update_types();
    end
    link.high_speed=high_speed;
    link.fs_pre_decode=fs_repeater_enable && !high_speed;
    if(link.fs_pre_decode) wait((|fs_ls_returning)!==1'b1);
    if(saved_token) begin
      saved_token=0; rc=0;
      payload.push_back(saved_word); info.push_back(saved_pid);
      sop=saved_sop;
    end else begin
      link.capture_frame(payload,info,rc,0,0,upstream_lpm_enabled());
      sop=link.last_packet_sop;
    end
    if(!lpm_asleep && !rc && info.size() && info[0]==12 && link.fs_pre_decode) begin
      handle_fs_pre();
      return;
    end
    if(rc || !info.size() || !payload.size()) return;
    pid=info[0]; ep=payload[0][10:7];
    if(pid==usb20_chk_pkg::EXT_PID && upstream_lpm_enabled()) begin
      respond_lpm(payload[0],sop); return;
    end
    if(lpm_asleep) return;
    if(split_hub && high_speed && pid==8) begin split_service(payload[0]); return; end
    if(pid==5) begin
      track_synch_sof(payload[0][10:0]);
      iso_boundary(1);
      if(hub_class_active()) accept_sof(payload[0][10:0],sop);
      else frame_number=payload[0];
      return;
    end
    if(payload[0][6:0]!=device_address &&
       !(hub_class_active() && !device_address && payload[0][6:0]==hub_address &&
         (ep==0 || (pid==9 && ep==hub_status_ep)))) return;
    interrupt_key={device_address[6:0],ep[3:0],1'b0};
    periodic_out=ep!=0 && high_speed && !iso_out[ep] &&
                 link.interrupt_shapes.exists(interrupt_key);
    if(pid==4 && high_speed) begin
      if(!interfaces.enabled(0,ep) || iso_out[ep] || periodic_out) return;
      q=new(); q.id=ep; q.meta=pid; q.write=0;
      q.code=(stalled[ep] || halt_out[ep])?14:((ping_busy[ep] || full_out(ep))?10:2);
      notify_request(q);
      send_packet(q.code,{});
      return;
    end
    if(!(pid inside {1,9,13})) return;
    q=new(); q.id=ep; q.meta=pid; q.write=pid!=9;
    if(pid==9) begin
      int n;
      bit accepted;
      notify_request(q);
      if(!interfaces.enabled(1,ep)) return;
      if(stalled[ep] || halt_in[ep]) begin send_packet(14,{}); return; end
      if(hub_class_active() && ep && ep==hub_status_ep) begin
        if(configuration) send_hub_status(ep);
        return;
      end
      if(ep && high_speed && iso_in[ep] && link.iso_shapes.exists({device_address[6:0],ep[3:0],1'b1})) begin
        bit [11:0] key;
        key={device_address[6:0],ep[3:0],1'b1};
        send_iso_group(ep,link.iso_shapes[key].mps,link.iso_shapes[key].transactions);
        return;
      end
      if(ep==0) begin
        if(class_pending inside {SET_HUB_DESCRIPTOR,SET_STRING_DESCRIPTOR}) begin
          stalled[0]=1; class_pending=-1; control_out.delete();
          send_packet(14,{});
          return;
        end
        // Standard SET_DESCRIPTOR takes effect before its successful status stage.
        if(pending_string_descriptor!=null) begin
          localized_strings[string_write_key]=pending_string_descriptor;
          pending_string_descriptor=null;
        end
        if(lpm_control_job!=null) begin
          if(!lpm_control_job.count) begin send_packet(10,{}); return; end
          control='{lpm_control_job.code}; lpm_control_job=null;
        end
        payload.delete(); n=control.size()<max_packet?control.size():max_packet;
        for(int i=0;i<n;i++) payload.push_back(control[i]);
      end else begin
        if(!in_queue[ep].size()) begin
          if(iso_in[ep]) send_packet(3,{}); else send_packet(10,{});
          return;
        end
        payload=in_queue[ep][0].data;
      end
      if(ep!=0 && iso_in[ep]) begin
        send_packet(3,payload); void'(in_queue[ep].pop_front()); return;
      end
      if(ep && high_speed && link.interrupt_shapes.exists({device_address[6:0],ep[3:0],1'b1})) begin
        bit [11:0] key;
        key={device_address[6:0],ep[3:0],1'b1};
        if(payload.size()>link.interrupt_shapes[key].mps) begin send_packet(10,{}); return; end
      end
      send_packet(in_toggle[ep]?11:3,payload);
      receive_ack(accepted);
      if(!accepted) missed_ack[ep]++;
      else begin
        in_toggle[ep]=!in_toggle[ep];
        if(ep==0) begin
          repeat(n) void'(control.pop_front());
          string_status_pending=0;
          apply_status();
        end else void'(in_queue[ep].pop_front());
      end
    end else begin
      link.capture_frame(payload,info,rc);
      if(ep && high_speed && pid==1 && iso_out[ep] && interfaces.enabled(0,ep) &&
         link.iso_shapes.exists({device_address[6:0],ep[3:0],1'b0})) begin
        bit [11:0] key;
        key={device_address[6:0],ep[3:0],1'b0};
        if(rc || !info.size() || !(info[0] inside {3,7,11,15})) begin
          save_token(payload,info,rc);
          receive_iso_group(q,0,link.iso_shapes[key].mps,link.iso_shapes[key].transactions,{});
        end else receive_iso_group(q,info[0],link.iso_shapes[key].mps,link.iso_shapes[key].transactions,payload);
        return;
      end
      if(rc || !info.size() || !(info[0] inside {3,11})) begin
        save_token(payload,info,rc); return;
      end
      if(!interfaces.enabled(0,ep)) return;
      if(ep!=0 && iso_out[ep] && pid==1) begin
        q.data=payload; notify_request(q); return;
      end
      if(pid==13) begin
        if(ep || payload.size()!=8 || info[0]!=3) return;
        in_toggle[0]=1; out_toggle[0]=1; stalled[0]=0; control.delete(); pending_address=-1;
        lpm_control_job=null;
        class_pending=-1; control_out.delete(); pending_hub_descriptor=null;
        pending_string_descriptor=null; string_status_pending=0;
        pending_configuration=-1; pending_halt=-1;
        pending_remote_wakeup=-1;
        pending_interface=-1;
        pending_port_action=PORT_ACTION_NONE; pending_device_test=0;
        if(hub_class_active() && (payload[0] inside {8'h23,8'ha3}))
          port_class_setup(payload);
        else if(hub_class_active() && (payload[0] inside {8'ha0,8'h20}))
          hub_class_setup(payload);
        else if(payload[0][6:5]==1) class_setup(payload);
        else if(payload[0][6:5]!=0) stalled[0]=1;
        else case(payload[1])
          5: pending_address=payload[2][6:0];
          6: begin
            int key,length;
            key=payload[3]*256+payload[2]; length=payload[6]+256*payload[7];
            if(payload[3]==8'h0f) begin
              if(payload[0]!=8'h80 || payload[2] || payload[4] || payload[5] || !bos_available())
                stalled[0]=1;
              else foreach(descriptors[BOS_DESCRIPTOR_KEY].data[i])
                if(i<length) control.push_back(descriptors[BOS_DESCRIPTOR_KEY].data[i]);
            end else if(payload[3]==3 && localized_strings.num()) begin
              get_localized_string(payload,length);
            end else if(dual_speed_descriptors && (payload[3] inside {1,2,6,7})) begin
              packet desc;
              desc=speed_descriptor(payload[3],payload[2]);
              if(desc==null || payload[0]!=8'h80 || payload[4] || payload[5]) stalled[0]=1;
              else foreach(desc.data[i]) if(i<length)
                control.push_back(payload[3]==7 && i==1 ? 32'd7 : desc.data[i]);
            end else if(descriptors.exists(key)) begin
              foreach(descriptors[key].data[i]) if(i<length) control.push_back(descriptors[key].data[i]);
            end else stalled[0]=1;
          end
          7: begin
            bit [23:0] key;
            int unsigned length;
            key={payload[5][7:0],payload[4][7:0],payload[2][7:0]};
            length={payload[7][7:0],payload[6][7:0]};
            if(!device_address || payload[0]!==0 || payload[3]!==3 ||
               $isunknown({payload[2][7:0],payload[4][7:0],payload[5][7:0],payload[6][7:0],payload[7][7:0]}) ||
               !string_writable.exists(key) || !string_writable[key] ||
               !(length inside {[2:254]}) || length[0]) stalled[0]=1;
            else begin
              string_write_key=key;
              class_pending=SET_STRING_DESCRIPTOR; expected_out=length;
            end
          end
          8: control.push_back(configuration);
          9: begin
            if(payload[0] || payload[3] || payload[4] || payload[5] || payload[6] || payload[7] ||
               (interfaces.loaded.num() && payload[2] && !interfaces.loaded.exists(payload[2])))
              stalled[0]=1;
            else pending_configuration=payload[2];
          end
          10: begin
            if(payload[0]!=8'h81 || payload[2] || payload[3] || payload[5] ||
               payload[6]!=1 || payload[7] || !interfaces.selected.exists(payload[4]))
              stalled[0]=1;
            else control.push_back(interfaces.selected[payload[4]]);
          end
          11: begin
            if(payload[0]!=1 || payload[3] || payload[5] || payload[6] || payload[7] ||
               !interfaces.supports(payload[4],payload[2])) stalled[0]=1;
            else begin pending_interface=payload[4]; pending_alt=payload[2]; end
          end
          12: begin
            bit [4:0] index;
            index={payload[4][7],payload[4][3:0]};
            if(payload[0]!==8'h82 || payload[2] || payload[3] || payload[5] ||
               payload[6]!==2 || payload[7] ||
               !supports_synch_frame(payload[4][7:0]) || !synch_anchor_valid[index])
              stalled[0]=1;
            else control='{32'(synch_anchor[index][7:0]),32'(synch_anchor[index][10:8])};
          end
          1,3: begin
            int endpoint;
            endpoint=payload[4][3:0];
            if(payload[0]==0 && payload[1]==3 && payload[2]==2 && payload[3]==0 &&
               payload[4]==0 && payload[6]==0 && payload[7]==0 && high_speed &&
               (payload[5] inside {[1:4]})) pending_device_test=payload[5][2:0];
            else if(payload[0]==0 && payload[2]==1 && payload[3]==0 && payload[4]==0 &&
               payload[5]==0 && payload[6]==0 && payload[7]==0 && can_remote_wake())
              pending_remote_wakeup=payload[1]==3;
            else if(payload[0]!=2 || payload[2]!=0 || payload[3]!=0 || !endpoint ||
               payload[4][6:4] || payload[5] || payload[6] || payload[7] ||
               !interfaces.enabled(payload[4][7],endpoint) ||
               (payload[4][7]?iso_in[endpoint]:iso_out[endpoint])) stalled[0]=1;
            else begin
              pending_halt=endpoint; pending_direction=payload[4][7];
              pending_set=payload[1]==3;
            end
          end
          0: begin
            int endpoint;
            bit halted;
            endpoint=payload[4][3:0]; halted=0;
            if(payload[0]==8'h82 && !interfaces.enabled(payload[4][7],endpoint)) stalled[0]=1;
            else if(payload[0]==8'h82)
              halted=stalled[endpoint] || (payload[4][7]?halt_in[endpoint]:halt_out[endpoint]);
            if(payload[0]==8'h80) begin
              if(payload[2] || payload[3] || payload[4] || payload[5] ||
                 payload[6]!=2 || payload[7]) stalled[0]=1;
              else control.push_back({30'b0,remote_wakeup_enabled,self_powered});
            end else control.push_back(halted);
            control.push_back(0);
          end
          default: stalled[0]=1;
        endcase
      end else begin
        if(stalled[ep] || halt_out[ep]) begin send_packet(14,{}); return; end
        if(periodic_out && payload.size()>link.interrupt_shapes[interrupt_key].mps) return;
        if(info[0]!=(out_toggle[ep]?11:3)) begin
          duplicate_out[ep]++; send_packet(2,{}); return;
        end
        if(ep && (ping_busy[ep] || full_out(ep))) begin send_packet(10,{}); return; end
        if(!ep && (pending_hub_descriptor!=null || string_status_pending)) begin
          // The toggle check above handles replay of the final data packet.
          pending_hub_descriptor=null; pending_string_descriptor=null;
          string_status_pending=0; stalled[0]=1;
          send_packet(14,{});
          return;
        end
        if(!ep && class_pending>=0) begin
          class_data(payload);
          if(stalled[0]) begin send_packet(14,{}); return; end
        end
        out_toggle[ep]=!out_toggle[ep];
      end
      q.data=payload; q.count=payload.size();
      if(ep && out_capacity[ep]) begin
        packet stored;
        stored=new q; out_queue[ep].push_back(stored);
      end
      q.code=(ep && high_speed && !periodic_out && full_out(ep))?6:2;
      if(ep && out_capacity[ep]) out_queue[ep][$].code=q.code;
      notify_request(q); send_packet(q.code,{});
    end
  endtask

  // Sample the resolved lines independently of packet decoding.
  bit fs_bus_reset_enable,fs_bus_reset_active;
  realtime fs_se0_since;
  bit fs_se0_tracking;

  always @(posedge clk or negedge rst_n) begin
    if(rst_n!==1 || high_speed || !fs_bus_reset_enable ||
       {dp_in,dm_in}!==2'b00 || link.oe!==0) begin
      fs_se0_tracking=0;
      fs_bus_reset_active=0;
    end else if(!fs_se0_tracking) begin
      fs_se0_tracking=1;
      fs_se0_since=$realtime;
    end else if($realtime-fs_se0_since>=2500ns) fs_bus_reset_active=1;
  end

  bit fs_suspend_enable,fs_suspended;
  bit hs_chirp_enable,hs_chirp_active;
  bit hs_suspend_enable,hs_suspended,hs_resume_pending,hs_seen_j;
  bit hub_global_resume_enable;
  bit fs_hub_k,hs_hub_k;
  bit [127:1] fs_hub_targets,hs_hub_targets;
  int unsigned fs_hub_wake_origin,hs_hub_wake_origin;
  wire hub_global_k=high_speed?hs_hub_k:fs_hub_k;
  wire [127:1] hub_global_targets=high_speed?hs_hub_targets:fs_hub_targets;
  bit fs_qualified_k;
  function automatic bit hub_global_eor();
    return high_speed?hs_resume_pending:fs_qualified_k;
  endfunction
  longint unsigned fs_suspends=0,fs_resumes=0;
  logic [1:0] fs_last_line;
  realtime fs_line_since;

  function automatic bit upstream_link_suspended();
    return high_speed?hs_suspended:fs_suspended;
  endfunction

  function automatic bit hub_global_suspended();
    return hub_global_resume_enable &&
           (high_speed?(split_hub && hs_suspended):(fs_repeater_enable && fs_suspended));
  endfunction

  function automatic bit [127:1] hub_resume_destinations(input int unsigned origin);
    bit [127:1] targets;
    targets='0;
    foreach(port_work[i])
      if(port_powered[i] && port_connected[i] && !port_disabled[i] &&
         !port_resetting[i] && !port_resuming[i] &&
         !port_l1[i] && !port_l1_busy[i] && (!port_suspended[i] || i==origin)) targets[i]=1;
    return targets;
  endfunction

  always @(posedge clk or negedge rst_n) begin
    logic [1:0] line_state;
    line_state={dp_in,dm_in};
    if(rst_n!==1 || fs_bus_reset_active || !fs_suspend_enable || high_speed || lpm_asleep) begin
      fs_suspended=0; fs_qualified_k=0; fs_line_since=$realtime;
      fs_last_line='x;
      fs_hub_k=0; fs_hub_targets='0; fs_hub_wake_origin=0;
      if(rst_n!==1) begin fs_suspends=0; fs_resumes=0; fs_wakeup_signals=0; end
    end else if(line_state!==fs_last_line) begin
      if(fs_suspended) begin
        if(fs_last_line===2'b01 && line_state===2'b00)
          fs_qualified_k=$realtime-fs_line_since>=20ms;
        else if(fs_last_line===2'b00 && line_state===2'b10 && fs_qualified_k &&
                $realtime-fs_line_since>=1250ns && $realtime-fs_line_since<=1500ns) begin
          fs_suspended=0; fs_resumes++; fs_qualified_k=0;
        end else fs_qualified_k=0;

        if(hub_global_suspended() && line_state===2'b01 && fs_last_line===2'b10) begin
          fs_hub_targets=hub_resume_destinations(fs_hub_wake_origin);
          fs_hub_k=1;
        end else begin
          fs_hub_k=0;
          if(!fs_qualified_k) fs_hub_wake_origin=0;
        end
      end
      fs_last_line=line_state; fs_line_since=$realtime;
    end else if(!fs_suspended && line_state===2'b10 && $realtime-fs_line_since>=3ms) begin
      fs_suspended=1; fs_suspends++; fs_qualified_k=0;
      fs_hub_k=0; fs_hub_targets='0; fs_hub_wake_origin=0;
      if(fs_repeater_enable) begin
        repeater_sof_seen=0; repeater_timer_locked=0; repeater_return_cutoff=0;
      end
    end
  end

  wire hs_full_speed_term=(hs_suspended && !hs_resume_pending) ||
                          (high_speed && lpm_asleep && !lpm_hs_eor);
  bit hs_wakeup_busy,hs_has_suspend_j;
  longint unsigned hs_suspends=0,hs_resumes=0,hs_wakeup_signals=0;
  logic [1:0] hs_last_line;
  realtime hs_line_since,hs_idle_since;

  always @(posedge clk or negedge rst_n) begin
    logic [1:0] line_state;
    line_state={dp_in,dm_in};
    if(rst_n!==1 || device_test_mode || hs_chirp_active || !hs_suspend_enable ||
       !high_speed || lpm_asleep) begin
      hs_suspended=0; hs_resume_pending=0; hs_seen_j=0;
      hs_hub_k=0; hs_hub_targets='0; hs_hub_wake_origin=0;
      hs_last_line='x; hs_line_since=$realtime; hs_idle_since=$realtime;
      hs_has_suspend_j=0;
      if(rst_n!==1) begin hs_suspends=0; hs_resumes=0; hs_wakeup_signals=0; end
    end else if(line_state!==hs_last_line) begin
      if(hs_suspended) begin
        // The first SE0-to-J transition is the normal idle termination change.
        if(hs_has_suspend_j || line_state!==2'b10 || hs_last_line!==2'b00)
          hs_idle_since=$realtime;
        if(line_state===2'b10) hs_has_suspend_j=1;
        hs_resume_pending=hs_last_line===2'b01 && line_state===2'b00 &&
                          hs_seen_j && $realtime-hs_line_since>=20ms;
        if(line_state===2'b01) begin
          hs_seen_j=hs_last_line===2'b10;
          if(hub_global_suspended() && hs_seen_j) begin
            hs_hub_targets=hub_resume_destinations(hs_hub_wake_origin);
            hs_hub_k=1;
          end
        end else begin
          hs_seen_j=0;
          hs_hub_k=0;
          if(!hs_resume_pending) hs_hub_wake_origin=0;
        end
      end
      hs_last_line=line_state; hs_line_since=$realtime;
    end else if(!hs_suspended && line_state===2'b00 && $realtime-hs_line_since>=3ms) begin
      hs_suspended=1; hs_suspends++; hs_seen_j=0;
      repeater_sof_seen=0; repeater_timer_locked=0; repeater_return_cutoff=0;
      hs_hub_k=0; hs_hub_targets='0; hs_hub_wake_origin=0;
      hs_has_suspend_j=0; hs_idle_since=hs_line_since;
    end else if(hs_resume_pending && line_state===2'b00 && $realtime-hs_line_since>=1334ns) begin
      hs_suspended=0; hs_resume_pending=0; hs_resumes++; hs_line_since=$realtime;
    end
  end

  // Only this worker may drive during suspend. Normal responses are blocked.
  task automatic fs_request_remote_wakeup(input time pulse_time,output int unsigned status);
    bit done;
    status=1;
    if($isunknown(pulse_time) || pulse_time<1ms || pulse_time>15ms) return;
    if(rst_n!==1) begin status=4; return; end
    if(!running || high_speed || !fs_suspend_enable || !fs_suspended ||
       !remote_wakeup_enabled || fs_wakeup_busy || link.oe!==0 ||
       {dp_in,dm_in}!==2'b10 || fs_last_line!==2'b10 ||
       $realtime-fs_line_since<5ms) begin status=2; return; end
    fs_wakeup_busy=1;
    link.dp_out=0; link.dm_out=1; link.oe=1;
    fork begin
      fork
        begin #(pulse_time); done=1; end
        wait(rst_n!==1);
      join_any
      disable fork;
    end join
    link.oe=0; fs_wakeup_busy=0;
    if(done && rst_n===1) begin fs_wakeup_signals++; status=0; end
    else status=4;
  endtask

  task automatic hs_request_remote_wakeup(input time pulse_time,output int unsigned status);
    bit done;
    status=1;
    if($isunknown(pulse_time) || pulse_time<1ms || pulse_time>15ms) return;
    if(rst_n!==1) begin status=4; return; end
    if(!running || !high_speed || !hs_suspend_enable || !hs_suspended || hs_resume_pending ||
       !remote_wakeup_enabled || hs_wakeup_busy || link.oe!==0 ||
       {dp_in,dm_in}!==2'b10 || hs_last_line!==2'b10 ||
       $realtime-hs_idle_since<5ms) begin status=2; return; end
    hs_wakeup_busy=1;
    {link.dp_out,link.dm_out}=2'b01; link.oe=1;
    fork begin
      fork
        begin #(pulse_time); done=1; end
        wait(rst_n!==1);
      join_any
      disable fork;
    end join
    link.oe=0; hs_wakeup_busy=0;
    if(done && rst_n===1) begin hs_wakeup_signals++; status=0; end
    else status=4;
  endtask

  function automatic void clear_hub_status_wake();
    hub_status_wake_pending=0;
    hub_status_wake_signals=0;
    hs_wakeup_busy=0;
  endfunction

  task automatic relay_hub_wake(input int unsigned port_no,output int unsigned status);
    status=2;
    if(!hub_global_suspended() || hub_global_k || !remote_wakeup_enabled ||
       (port_no && (port_disabled[port_no] || port_resuming[port_no]))) return;
    if(high_speed) begin
      if(hs_hub_wake_origin) return;
      hs_hub_wake_origin=port_no;
      hs_request_remote_wakeup(2ms,status);
      if(status) hs_hub_wake_origin=0;
    end else begin
      if(fs_hub_wake_origin) return;
      fs_hub_wake_origin=port_no;
      fs_request_remote_wakeup(2ms,status);
      if(status) fs_hub_wake_origin=0;
    end
  endtask

  task automatic serve_hub_lpm_wake();
    int unsigned status;
    forever begin
      wait(hub_l1_wake_pending);
      while(hub_upstream_l1() && !lpm_recovering && lpm_accepted.remote_wake) begin
        if(lpm_asleep && {dp_in,dm_in}===2'b10 && link.oe===1'b0 && !lpm_wake_busy &&
           !lpm_duplicate_window && $realtime-lpm_entered_at>=50us) begin
          lpm_request_remote_wakeup(status);
          if(!status) break;
        end
        link.sample_edge();
      end
      hub_l1_wake_pending=0;
    end
  endtask

  task automatic serve_hub_status_wake();
    int unsigned status;
    forever begin
      wait(hub_status_wake_pending);
      while(hub_global_suspended() && remote_wakeup_enabled) begin
        if(!hub_global_k && !fs_wakeup_busy && !hs_wakeup_busy &&
           link.oe===1'b0 && {dp_in,dm_in}===2'b10 &&
           (high_speed?hs_last_line:fs_last_line)===2'b10 &&
           $realtime-(high_speed?hs_idle_since:fs_line_since)>=5ms) begin
          relay_hub_wake(0,status);
          if(status==0) begin
            hub_status_wake_signals++;
            wait(!hs_suspended && !fs_suspended);
            break;
          end
        end
        link.sample_edge();
      end
      hub_status_wake_pending=0;
    end
  endtask

  always @(repeater_request or repeater_return_cutoff or negedge rst_n) begin
    if(rst_n!==1) begin
      repeater_owner=0;
      repeater_blocked='0;
      foreach(repeater_collisions[i]) repeater_collisions[i]=0;
    end else begin
      for(int i=1;i<=127;i++)
        if(repeater_request[i]!==1'b1) repeater_blocked[i]=0;
      if(repeater_owner && repeater_request[repeater_owner]!==1'b1)
        repeater_owner=0;
      if(repeater_return_cutoff) repeater_owner=0;
      for(int i=1;i<=127;i++) begin
        if(repeater_request[i]!==1'b1 || repeater_blocked[i]) continue;
        if(repeater_return_cutoff) repeater_blocked[i]=1;
        else if(!repeater_owner) repeater_owner=i;
        else if(repeater_owner!=i) begin
          repeater_blocked[i]=1;
          repeater_collisions[i]++;
        end
      end
    end
  end

  function automatic void isolate_babbler(input int port_no,input bit hs_frame);
    port_disabled[port_no]=1;
    port_enable_change[port_no]=1;
    port_suspended[port_no]=0;
    port_resuming[port_no]=0;
    recovery_until[port_no]=0;
    if(hs_frame) hs_babble_events[port_no]++;
    else fs_babble_events[port_no]++;
    note_hub_status_change();
    discard_port_work(port_no);
  endfunction

  task automatic guard_repeater_frame();
    realtime eof1,eof2,delay_time;
    longint unsigned serial;
    bit hs_frame,require_eop;
    forever begin
      wait(repeater_timer_locked);
      serial=repeater_sof_serial;
      hs_frame=repeater_timing_hs;
      eof1=repeater_previous_sof+repeater_frame_period-
           (hs_frame?560*HS_BIT_INTERVAL:32*FS_BIT_INTERVAL);
      eof2=repeater_previous_sof+repeater_frame_period-
           (hs_frame?64*HS_BIT_INTERVAL:10*FS_BIT_INTERVAL);
      fork
        begin
          delay_time=eof1-$realtime;
          if(delay_time>0.0) #(delay_time);
          if(repeater_timer_locked && serial==repeater_sof_serial) begin
            require_eop=!hs_frame &&
                (|(repeater_return_driving & port_repeater_nonidle))===1'b1;
            repeater_return_cutoff=1;
            if(require_eop) begin
              fs_eof_eop_j=0; fs_eof_eop_oe=1;
              #(2*FS_BIT_INTERVAL);
              fs_eof_eop_j=1;
              #(FS_BIT_INTERVAL);
              fs_eof_eop_oe=0;
            end
          end
          delay_time=eof2-$realtime;
          if(delay_time>0.0) #(delay_time);
          if(repeater_timer_locked && serial==repeater_sof_serial)
            foreach(port_work[i])
              if(port_repeater_nonidle[i]===1'b1) isolate_babbler(i,hs_frame);
        end
        wait(!repeater_timer_locked || repeater_sof_serial!=serial);
      join_any
      disable fork;
      fs_eof_eop_oe=0;
      wait(!repeater_timer_locked || repeater_sof_serial!=serial);
    end
  endtask

  task automatic serve_lpm();
    forever begin
      logic [1:0] observed,previous;
      realtime line_since;
      time minimum_k;
      bit qualified_eor,resumed;
      wait(lpm_entry_pending);
      while(lpm_duplicate_window || $realtime<lpm_enter_at) link.sample_edge();
      lpm_entry_pending=0;
      lpm_asleep=1;
      lpm_entered_at=$realtime;
      lpm_resume_service_at=0; lpm_device_wake=0;
      lpm_entries++;

      previous={dp_in,dm_in}; line_since=$realtime;
      qualified_eor=0; resumed=0;
      while(!resumed) begin
        link.sample_edge();
        observed={dp_in,dm_in};
        if(lpm_ls_retry_rx && !lpm_duplicate_window &&
           $realtime>=lpm_ls_retry_until+usb20_chk_pkg::LPM_LS_PREFIX_BUDGET)
          lpm_ls_retry_rx=0;
        if(observed!==previous) begin
          if(previous===2'b01 && observed===2'b00) begin
            minimum_k=lpm_besl_enable && !lpm_device_wake ?
              usb20_chk_pkg::lpm_resume_duration(lpm_accepted.hird,1)-1us : 49us;
            qualified_eor=line_since-lpm_entered_at>=50us &&
                          $realtime-line_since>=minimum_k && !lpm_wake_busy;
            lpm_hs_eor=qualified_eor && high_speed;
          end else if(!high_speed && qualified_eor && previous===2'b00 &&
                      observed===2'b10 && $realtime-line_since>=1250ns &&
                      $realtime-line_since<=1500ns) resumed=1;
          else begin
            qualified_eor=0;
            lpm_hs_eor=0;
            lpm_resume_service_at=0;
          end
          if(qualified_eor && previous===2'b01 && lpm_besl_enable)
            lpm_resume_service_at=line_since+usb20_chk_pkg::lpm_besl_latency(lpm_accepted.hird);
          if(previous===2'b01) lpm_device_wake=0;
          previous=observed; line_since=$realtime;
        end else if(observed===2'b00) begin
          if(high_speed && qualified_eor && $realtime-line_since>=2us) resumed=1;
          else if(!qualified_eor && !hs_chirp_enable &&
                  $realtime-line_since>=(high_speed?3100us:2500ns)) begin
            lpm_bus_reset=1;
            wait(!lpm_bus_reset);
          end
        end
      end
      lpm_recovering=1; lpm_eor_serial++;
      #10us;
      lpm_asleep=0; lpm_hs_eor=0; lpm_ls_retry_rx=0; lpm_recovering=0;
      lpm_resumes++;
    end
  endtask

  task automatic lpm_request_remote_wakeup(output int unsigned status);
    bit sent;
    int unsigned epoch;
    status=2; sent=0; epoch=reset_epoch;
    if(rst_n!==1) begin status=4; return; end
    if(!running || !lpm_asleep || lpm_recovering || lpm_hs_eor || !lpm_accepted.remote_wake ||
       lpm_wake_busy || lpm_duplicate_window || link.oe!==0 || {dp_in,dm_in}!==2'b10 ||
       $realtime-lpm_entered_at<50us) return;
    lpm_wake_busy=1; lpm_device_wake=1;
    {link.dp_out,link.dm_out}=2'b01; link.oe=1;
    fork begin
      fork
        begin #50us; sent=1; end
        wait(rst_n!==1 || !lpm_asleep || reset_epoch!=epoch);
      join_any
      disable fork;
    end join
    if(reset_epoch==epoch) begin link.oe=0; lpm_wake_busy=0; end
    status=(sent && rst_n===1 && reset_epoch==epoch)?0:4;
  endtask

  task automatic serve_awake();
    forever begin
      wait(!fs_suspended && !hs_suspended && (!lpm_asleep || lpm_ls_retry_rx));
      if(device_test_mode) link.run_hs_test_mode(device_test_mode,1);
      fork begin
        fork
          begin forever respond(); end
          wait(fs_suspended || hs_suspended || (lpm_asleep && !lpm_ls_retry_rx) || device_test_mode!=0);
        join_any
        disable fork;
      end join
      // Release any partial packet without resetting USB address or toggles.
      fs_pre_active=0;
      fs_pre_payload=0;
      link.idle();
    end
  endtask

  wire chirp_reset_se0=rst_n===1 && !device_test_mode && link.oe===0 && {dp_in,dm_in}===2'b00;

  task automatic detect_chirp_reset(output bit detected);
    time filter_time;
    detected=0;
    forever begin
      wait(hs_chirp_enable && chirp_reset_se0);
      filter_time=high_speed?3100us:10us;
      fork
        begin
          #(filter_time);
          detected=hs_chirp_enable && chirp_reset_se0;
        end
        wait(!hs_chirp_enable || !chirp_reset_se0);
      join_any
      disable fork;
      if(detected) return;
    end
  endtask

  task automatic sample_host_chirps();
    logic [1:0] observed,expected;
    int count;
    bit qualified;
    expected=2'b01;
    count=0;
    while(count<6) begin
      wait({dp_in,dm_in}===2'b01 || {dp_in,dm_in}===2'b10);
      observed={dp_in,dm_in};
      qualified=0;
      fork
        begin #2500ns; qualified={dp_in,dm_in}===observed; end
        wait({dp_in,dm_in}!==observed);
      join_any
      disable fork;
      if(qualified && observed===expected) begin
        count++;
        expected=~expected;
      end else if(qualified && observed===2'b01) begin
        count=1; expected=2'b10;
      end else begin
        count=0; expected=2'b01;
      end
      if(count<6) begin
        wait({dp_in,dm_in}!==observed);
        if({dp_in,dm_in}===2'b00) begin count=0; expected=2'b01; end
      end
    end
    high_speed=1;
  endtask

  task automatic respond_reset_chirp();
    high_speed=0;
    hs_chirp_active=1;
    fork begin
      fork
        begin
          {link.dp_out,link.dm_out}=2'b01; link.oe=1;
          #1200us; link.oe=0;
          fork begin
            fork
              sample_host_chirps();
              #2ms;
            join_any
            disable fork;
          end join
          if(high_speed) begin
            wait({dp_in,dm_in}===2'b00);
            #500us;
          end else wait({dp_in,dm_in}===2'b10);
        end
        wait(rst_n!==1);
      join_any
      disable fork;
    end join
    link.idle();
    if(rst_n!==1) high_speed=0;
    hs_chirp_active=0;
  endtask

  task automatic serve();
    if(running) $fatal(1,"Responder already active");
    if(lpm_low_speed && (high_speed || hs_chirp_enable || fs_repeater_enable || split_hub))
      $fatal(1,"Low-Speed LPM requires a direct Low-Speed device profile");
    if(dual_speed_descriptors)
      foreach(speed_device[i])
        if(speed_config_count[i]!=speed_device[i].data[17])
          $fatal(1,"USB dual-speed registration requires all advertised configurations");
    running=1;
    idle();
    forever begin
      bit negotiated_reset,discard_for_reset;
      wait(rst_n===1);
      fork
        serve_awake();
        serve_lpm();
        guard_repeater_frame();
        serve_hub_status_wake();
        serve_hub_lpm_wake();
        wait(rst_n!==1 || lpm_bus_reset || (fs_bus_reset_active && !hs_chirp_enable));
        detect_chirp_reset(negotiated_reset);
      join_any
      disable fork;
      discard_for_reset=flush_on_reset || fs_bus_reset_active || lpm_bus_reset || negotiated_reset;
      idle();
      reset_epoch++;
      if(discard_for_reset) discard_queued();
      if(negotiated_reset && rst_n===1) begin
        link.iso_shapes.delete();
        link.interrupt_shapes.delete();
        respond_reset_chirp();
      end
      else wait(!fs_bus_reset_active || hs_chirp_enable || rst_n!==1);
    end
  endtask

  longint unsigned last_ticket=0;
  task automatic notify_request(input packet q,input bit reactive=0);
    packet snapshot;
    last_ticket++;
    q.ticket=last_ticket; q.epoch=reset_epoch;
    q.needs_reply=reactive;
    snapshot=new q;

    requests.put(snapshot);
  endtask
  function automatic void discard_queued();
    packet old;
    foreach(in_queue[ep]) begin in_queue[ep].delete(); out_queue[ep].delete(); end
    while(requests.try_get(old)) begin end
    while(replies.try_get(old)) begin end

  endfunction
endinterface


// One independent transaction translator per port. The upstream and
// downstream links share reset but use different bit clocks.
module usb20_tt_port #(parameter int PORT_NO=1,parameter bit LOW_SPEED=0,
                       parameter int unsigned TIMEOUT_BITS=0,
                       parameter bit STREAM_ISO=1,parameter bit FORWARD_SOF=1,
                       parameter int unsigned ISO_LEAD_BITS=64,
                       parameter bit DETECT_CONNECTION=0,parameter bit AUTO_SPEED=0,
                       parameter bit HS_CAPABLE=0)
    (usb20_responder_if hub,input logic bit_clk,
     input wire dp_in,dm_in,output wire dp_out,dm_out,oe);
  timeunit 1ns; timeprecision 1ps;
  import usb20_responder_pkg::*;
  localparam bit TRACK_CONNECTION=DETECT_CONNECTION || AUTO_SPEED;
  bit [2:0] low_speed_divider;
  wire low_speed=AUTO_SPEED?hub.port_low_speed[PORT_NO]:LOW_SPEED;
  wire downstream_clk=(HS_CAPABLE && hub.port_high_speed[PORT_NO]) ? hub.clk :
                      (AUTO_SPEED && low_speed ? low_speed_divider[2] : bit_clk);
  always @(posedge bit_clk or negedge hub.rst_n) begin
    if(hub.rst_n!==1) low_speed_divider<=0;
    else if(AUTO_SPEED) low_speed_divider<=low_speed_divider+3'd1;
  end
  usb20_if bus(downstream_clk,hub.rst_n);
  assign hub.port_l1_full_speed_term[PORT_NO]=bus.hs_full_speed_term && bus.host_lpm_in_l1;
  assign bus.dp_in=low_speed?dm_in:dp_in;
  assign bus.dm_in=low_speed?dp_in:dm_in;
  assign dp_out=low_speed?bus.dm_out:bus.dp_out;
  assign dm_out=low_speed?bus.dp_out:bus.dm_out;
  assign oe=bus.oe;
  longint unsigned forwarded,errors,frame_markers,missed_markers;
  task automatic emit_marker(input packet q);
    bus.tick();
    if(hub.port_suspended[PORT_NO] || hub.port_l1[PORT_NO] || hub.port_l1_busy[PORT_NO] ||
       q.ticket!=hub.sof_generation) begin missed_markers++; return; end
    if(low_speed) begin
      // finish_packet drives two SE0 bits followed by the normalized idle J.
      bus.oe=1; bus.finish_packet(0);
      repeat(2) bus.tick();
    end else bus.host_packet(5,0,0,q.address,{});
    frame_markers++;
  endtask

  task automatic execute(input packet q,output packet result);
    logic [31:0] bytes[$],info[$];
    int unsigned status,et,ep,token;
    bit iso,slow;
    result=new(); result.id=q.id; result.meta=q.meta; result.side=q.side;
    result.epoch=q.epoch; result.address=q.address; result.write=q.write;
    result.code=12;
    token=q.side[0]; ep=(q.id>>1)&15; et=q.meta[18:17];
    iso=et==1; slow=iso?0:q.meta[15];
    if(slow!=low_speed || (slow && (et inside {1,2})) ||
       (token==13 && (ep || et || q.data.size()!=8 || q.side[1]!=3))) return;
    if(q.data.size()>(slow?8:iso?1023:64)) return;
    // Start only at a local launch edge, even for an asynchronous SSPLIT.
    bus.tick();
    if(q.cancelled || hub.port_suspended[PORT_NO]) return;
    if(iso && q.write && q.stream!=null) begin
      repeat(ISO_LEAD_BITS) bus.tick();
      if(q.cancelled || q.stream.failed || hub.port_suspended[PORT_NO]) return;
      bus.host_packet(1,q.address,ep,0,{});
      bus.emit_iso_stream(q.stream);
      if(!q.stream.failed) result.code=2;
      repeat(2) bus.tick();
      return;
    end
    if(q.write) begin
      bus.host_packet(token,q.address,ep,0,{});
      bus.host_emit(q.side[1],0,0,0,q.data);
      if(iso) begin result.code=2; repeat(2) bus.tick(); return; end
    end else bus.host_emit(9,q.address,ep,0,{});
    if(iso && STREAM_ISO && !q.write && !q.cancelled) begin
      result.stream=new();
      bus.iso_rx=result.stream;
      hub.translated[q.id].push_back(result);
      bus.capture_frame(bytes,info,status);
      bus.iso_rx=null;
      result.stream.failed=status!=0 || !info.size() || info[0]!=3 ||
                           result.stream.octets.size()!=bytes.size();
      if(!result.stream.failed) result.code=3;
      result.stream.sealed=1;
      repeat(2) bus.tick();
      return;
    end
    bus.capture_frame(bytes,info,status);
    if(status || !info.size()) return;
    if(q.write) begin
      if(info[0] inside {2,10,14}) result.code=info[0];
    end else if(!iso && (info[0] inside {10,14})) result.code=info[0];
    else if((info[0]==3 || (!iso && info[0]==11)) &&
            bytes.size()<=(slow?8:iso?1023:64)) begin
      result.code=info[0]; result.data=bytes; result.count=bytes.size();
      if(!iso) begin
        repeat(2) bus.tick();
        bus.host_packet(2,0,0,0,{});
      end
    end
    repeat(2) bus.tick();
  endtask

  task automatic end_port_resume();
    bus.dp_out=0; bus.dm_out=0;
    if(hub.port_high_speed[PORT_NO]) begin
      #1334ns;
    end else begin
      repeat(low_speed?2:16) bus.tick();
      bus.dp_out=1; bus.dm_out=0;
      repeat(low_speed?1:8) bus.tick();
    end
  endtask

  task automatic resume_port();
    bus.tick();
    bus.oe=1; bus.dp_out=0; bus.dm_out=1;
    #20ms;
    bus.tick();
    hub.port_suspend_change[PORT_NO]=1;
    hub.note_hub_status_change();
    end_port_resume();
    bus.oe=0;
    hub.recovery_until[PORT_NO]=$time+10ms;
    hub.port_suspended[PORT_NO]=0;
    hub.port_resuming[PORT_NO]=0;
  endtask

  wire upstream_suspended=hub.high_speed?hub.hs_suspended:hub.fs_suspended;
  wire global_suspend=hub.hub_global_resume_enable && upstream_suspended &&
                      (hub.high_speed?hub.split_hub:hub.fs_repeater_enable);
  wire global_resume_k=hub.hub_global_k && hub.hub_global_targets[PORT_NO];
  wire remote_wake_k=(hub.high_speed?hub.split_hub:hub.fs_repeater_enable) &&
                     !(hub.hub_lpm_enable && (hub.lpm_entry_pending || hub.lpm_asleep)) &&
                     hub.port_connected[PORT_NO] && !hub.port_disabled[PORT_NO] &&
                     !hub.port_resuming[PORT_NO] &&
                     (global_suspend?!hub.hub_global_k:
                      (!upstream_suspended && hub.port_suspended[PORT_NO])) &&
                     bus.oe===1'b0 && {bus.dp_in,bus.dm_in}===2'b01;

  task automatic reflect_global_resume();
    realtime started,remaining;
    bit selective_origin;
    started=$realtime;
    selective_origin=hub.port_suspended[PORT_NO];
    bus.dp_out=0; bus.dm_out=1; bus.oe=1;
    wait(!global_resume_k);
    if(hub.hub_global_eor()) begin
      remaining=20ms-($realtime-started);
      if(remaining>0.0) #(remaining);
      bus.tick();
      end_port_resume();
      bus.oe=0;
      hub.recovery_until[PORT_NO]=$time+10ms;
      if(selective_origin) begin
        hub.port_suspended[PORT_NO]=0;
        hub.port_suspend_change[PORT_NO]=1;
      end
    end else bus.idle();
  endtask

  task automatic detect_port_wake();
    bit qualified;
    int unsigned status;
    forever begin
      wait(remote_wake_k);
      qualified=0;
      fork
        begin #2500ns; qualified=remote_wake_k; end
        wait(!remote_wake_k);
      join_any
      disable fork;
      if(qualified) begin
        if(global_suspend) hub.relay_hub_wake(PORT_NO,status);
        else hub.queue_port_resume(PORT_NO);
      end
      wait(!remote_wake_k);
    end
  endtask

  task automatic enter_port_l1(input packet item);
    usb20_chk_pkg::lpm_attributes_t attributes;
    bit [3:0] reply_pid;
    int unsigned status;
    attributes='{reserved:0,remote_wake:item.meta[4],hird:item.meta[3:0],link_state:1};
    bus.high_speed=hub.port_high_speed[PORT_NO];
    bus.lpm_low_speed=low_speed;
    fork
      begin
        bus.tick();
        bus.host_lpm_request(item.address[6:0],0,attributes,reply_pid,status,0,3,item.meta[5]);
      end
      wait(item.cancelled || item.epoch!=hub.reset_epoch);
    join_any
    disable fork;
    if(item.cancelled || item.epoch!=hub.reset_epoch) begin bus.idle(); return; end
    item.code=32'h11;
    if(!status) case(reply_pid)
      2: begin
        item.code=0; hub.port_l1[PORT_NO]=1;
        hub.port_l1_besl[PORT_NO]=item.meta[5];
        hub.port_l1_code[PORT_NO]=item.meta[3:0];
      end
      6: item.code=32'h10;
      14: item.code=32'h30;
      default: ;
    endcase
    hub.port_l1_busy[PORT_NO]=0;
    hub.port_l1_job[PORT_NO]=null;
    item.count=1;
  endtask

  task automatic complete_port_l1_resume();
    realtime remaining;
    if(!hub.port_l1[PORT_NO] || hub.port_disabled[PORT_NO]) return;
    bus.clear_host_lpm();
    hub.port_l1[PORT_NO]=0;
    hub.port_l1_besl[PORT_NO]=0; hub.port_l1_code[PORT_NO]=0;
    hub.port_l1_change[PORT_NO]=1;
    hub.note_hub_status_change();
    // Report the completed exit separately from admission of new traffic.
    remaining=bus.host_lpm_service_at-$realtime;
    if(remaining>0.0) #(remaining);
    hub.port_resuming[PORT_NO]=0;
  endtask

  task automatic resume_port_l1(input bit [3:0] hird);
    int unsigned status;
    bus.host_lpm_accepted.hird=hird;
    bus.host_lpm_resume(0,60us,status,0);
    if(!status) complete_port_l1_resume();
    else hub.port_resuming[PORT_NO]=0;
  endtask

  wire l1_wake_k=hub.port_l1[PORT_NO] && !hub.port_disabled[PORT_NO] &&
      !hub.port_resuming[PORT_NO] && bus.host_lpm_accepted.remote_wake &&
      bus.oe===1'b0 && {bus.dp_in,bus.dm_in}===2'b01;

  task automatic relay_port_l1_wake(input realtime wake_started,input time service_latency);
    int unsigned upstream_eor,epoch;
    bit reflected;
    upstream_eor=hub.lpm_eor_serial; epoch=hub.reset_epoch; reflected=0;
    // Only the originating downstream link is driven. Adjacent low-power links stay put.
    {bus.dp_out,bus.dm_out}=2'b01; bus.oe=1;
    hub.hub_l1_wake_pending=1;
    fork begin
      fork
        begin
          wait(hub.lpm_eor_serial!=upstream_eor || hub.reset_epoch!=epoch);
          reflected=hub.reset_epoch==epoch && hub.lpm_recovering;
        end
        #944us;
      join_any
      disable fork;
    end join
    if(reflected && hub.rst_n===1 && hub.port_l1[PORT_NO]) begin
      bus.finish_l1_resume(service_latency,wake_started,0);
      complete_port_l1_resume();
    end else begin
      bus.oe=0;
      hub.port_resuming[PORT_NO]=0;
    end
  endtask

  task automatic detect_port_l1_wake();
    bit qualified;
    realtime wake_started;
    time service_latency;
    forever begin
      wait(l1_wake_k);
      wake_started=$realtime;
      qualified=0;
      fork
        begin #2500ns; qualified=l1_wake_k; end
        wait(!l1_wake_k);
      join_any
      disable fork;
      if(qualified && l1_wake_k) begin
        hub.port_resuming[PORT_NO]=1;
        service_latency=bus.host_lpm_besl ?
          usb20_chk_pkg::lpm_besl_latency(bus.host_lpm_accepted.hird) : 0;
        fork
          begin
            if(hub.hub_upstream_l1() && hub.lpm_accepted.remote_wake &&
               !hub.lpm_recovering)
              relay_port_l1_wake(wake_started,service_latency);
            else begin
              bus.drive_l1_resume(60us,service_latency,wake_started,0);
              complete_port_l1_resume();
            end
          end
          wait(hub.port_disabled[PORT_NO] || !hub.port_resuming[PORT_NO]);
        join_any
        disable fork;
        if(hub.port_disabled[PORT_NO]) bus.idle();
      end
      wait(!l1_wake_k);
    end
  endtask

  task automatic forward_port();
    packet q,r;
    forever begin
      hub.port_work[PORT_NO].get(q);
      if(q.epoch!=hub.reset_epoch) continue;
      if(q.side[0]==hub.PORT_RESUME_JOB) begin resume_port(); continue; end
      if(q.side[0]==hub.PORT_L1_ENTRY_JOB) begin
        if(!q.cancelled) enter_port_l1(q);
        continue;
      end
      if(q.side[0]==hub.PORT_L1_RESUME_JOB) begin
        if(hub.port_l1[PORT_NO]) resume_port_l1(q.meta[3:0]);
        continue;
      end
      if(hub.hub_upstream_l1() || hub.port_suspended[PORT_NO] ||
         hub.port_l1[PORT_NO] || hub.port_l1_busy[PORT_NO]) continue;
      if(q.side[0]==5) begin emit_marker(q); continue; end
      hub.tt_active[PORT_NO]=q;
      while(hub.tt_shared && (|hub.tt_wire_busy) && !q.cancelled && !hub.tt_stopped[PORT_NO])
        bus.tick();
      if(q.cancelled) begin hub.tt_active.delete(PORT_NO); continue; end
      if(hub.tt_stopped[PORT_NO]) begin
        hub.tt_held[PORT_NO].push_back(q);
        hub.tt_active.delete(PORT_NO);
        continue;
      end
      hub.tt_wire_busy[PORT_NO]=1;
      execute(q,r);
      hub.tt_wire_busy[PORT_NO]=0;
      hub.tt_active.delete(PORT_NO);
      if(q.cancelled || hub.rst_n!==1 || q.epoch!=hub.reset_epoch ||
         hub.port_suspended[PORT_NO]) continue;
      if(r.code==12) errors++; else forwarded++;
      if(q.meta[18:17]!=1 || !q.write) begin
        if(r.stream==null) hub.translated[q.id].push_back(r);
        hub.translating.delete(q.id);
      end
    end
  endtask

  wire [1:0] raw_pins={dp_in,dm_in};
  wire receiver_enabled=bus.oe===1'b0 && hub.rst_n===1 && hub.port_powered[PORT_NO] &&
                        hub.port_test_mode[PORT_NO]==0 &&
                        !hub.port_resetting[PORT_NO] && !hub.port_resuming[PORT_NO];
  wire connect_candidate=receiver_enabled &&
      (!HS_CAPABLE || hub.port_hs_present[PORT_NO]===1'b1) &&
      (((AUTO_SPEED || !LOW_SPEED) && raw_pins===2'b10) ||
       ((AUTO_SPEED || LOW_SPEED) && raw_pins===2'b01));
  wire disconnect_candidate=receiver_enabled &&
      (HS_CAPABLE && hub.port_high_speed[PORT_NO]?
       hub.port_hs_present[PORT_NO]===1'b0:
       (raw_pins===2'b00 || raw_pins===2'b11));
  realtime disconnect_guard_until;

  always @(posedge hub.port_disabled[PORT_NO] or posedge hub.port_suspended[PORT_NO]
           or posedge hub.port_l1[PORT_NO] or negedge hub.rst_n) begin
    if(hub.rst_n!==1) disconnect_guard_until=0;
    else disconnect_guard_until=$realtime+4ms;
  end

  task automatic monitor_connection();
    logic [1:0] connect_level;
    forever begin
      wait(hub.port_powered[PORT_NO]);
      while(hub.port_powered[PORT_NO] && !hub.hub_port_power_ready(PORT_NO))
        #(hub.switch_ready_at[hub.power_group[PORT_NO]]-$time);
      wait(connect_candidate || !hub.port_powered[PORT_NO]);
      if(!hub.hub_port_power_ready(PORT_NO)) continue;
      connect_level=raw_pins;
      fork
        begin
          #2500ns;
          if(connect_candidate && raw_pins===connect_level && hub.hub_port_power_ready(PORT_NO)) begin
            hub.stream_iso[PORT_NO]=STREAM_ISO && connect_level==2'b10;
            hub.update_port_connection(PORT_NO,1,connect_level==2'b01);
          end
        end
        wait(!connect_candidate || raw_pins!==connect_level);
      join_any
      disable fork;
      if(!hub.port_connected[PORT_NO]) continue;
      while(hub.port_connected[PORT_NO]) begin
        wait(disconnect_candidate || !hub.port_connected[PORT_NO]);
        if(!hub.port_connected[PORT_NO]) break;
        fork
          begin
            do begin
              if($realtime<disconnect_guard_until)
                #(disconnect_guard_until-$realtime);
              #2500ns;
            end while($realtime<disconnect_guard_until+2500ns);
            if(disconnect_candidate) hub.update_port_connection(PORT_NO,0,0);
          end
          wait(!disconnect_candidate || !hub.port_connected[PORT_NO]);
        join_any
        disable fork;
      end
    end
  endtask

  task automatic drive_port_reset();
    int unsigned reset_status;
    bus.tick();
    if(HS_CAPABLE && !low_speed) begin
      bus.high_speed=hub.port_high_speed[PORT_NO];
      bus.host_reset_negotiate(10ms,0,reset_status,0);
      if(hub.port_hs_present[PORT_NO]!==1'b1) reset_status=3;
      hub.port_high_speed[PORT_NO]=reset_status==0;
    end else begin
      bus.dp_out=0; bus.dm_out=0; bus.oe=1;
      #10ms;
      bus.tick();
      bus.oe=0;
      bus.tick();
      reset_status=({bus.dp_in,bus.dm_in}===2'b10) ? 2 : 3;
    end
    if(reset_status inside {0,2}) begin
      hub.recovery_until[PORT_NO]=$time+10ms;
      hub.port_disabled[PORT_NO]=0;
      hub.port_reset_change[PORT_NO]=1;
    end else hub.port_enable_change[PORT_NO]=1;
    hub.note_hub_status_change();
    hub.port_resetting[PORT_NO]=0;
  endtask

  task automatic run_port();
    packet canceled;
    forever begin
      wait(hub.port_resetting[PORT_NO] ||
           (!hub.port_disabled[PORT_NO] &&
            (global_resume_k || !global_suspend || hub.port_resuming[PORT_NO])));
      if(hub.port_resetting[PORT_NO]) begin
        fork
          drive_port_reset();
          wait(!hub.port_resetting[PORT_NO]);
        join_any
        disable fork;
      end else if(global_resume_k) begin
        fork
          reflect_global_resume();
          wait(hub.port_disabled[PORT_NO]);
        join_any
        disable fork;
      end else begin
        fork
          forward_port();
          wait(hub.port_disabled[PORT_NO] ||
               (global_suspend && !hub.port_resuming[PORT_NO]));
        join_any
        disable fork;
        if(hub.tt_active.exists(PORT_NO)) begin
          canceled=hub.tt_active[PORT_NO];
          if(!canceled.cancelled) begin
            hub.cancel_tt_packet(canceled);
            hub.translating.delete(canceled.id);
            hub.translated.delete(canceled.id);
            hub.partial_iso.delete(canceled.id);
          end
        end
      end
      if(hub.port_l1_busy[PORT_NO]) hub.cancel_port_lpm(PORT_NO);
      hub.tt_wire_busy[PORT_NO]=0;
      hub.tt_active.delete(PORT_NO);
      bus.iso_rx=null;
      if(!hub.port_l1[PORT_NO] && !hub.port_resuming[PORT_NO]) bus.idle();
      if(!hub.port_high_speed[PORT_NO]) bus.high_speed=0;
    end
  endtask

  initial begin
    hub.attach_port(PORT_NO,TRACK_CONNECTION);
    hub.port_low_speed[PORT_NO]=LOW_SPEED;
    hub.forward_sof[PORT_NO]=FORWARD_SOF;
    hub.stream_iso[PORT_NO]=STREAM_ISO && !LOW_SPEED;
    bus.high_speed=0; bus.capture_timeout=TIMEOUT_BITS;
    forever begin
      bus.iso_rx=null; bus.idle();
      wait(hub.rst_n===1);
      fork
        run_port();
        detect_port_wake();
        detect_port_l1_wake();
        begin
          if(TRACK_CONNECTION) monitor_connection();
          else wait(hub.rst_n!==1);
        end
        wait(hub.rst_n!==1);
      join_any
      disable fork;
    end
  end
endmodule


// Digital HS repeater. Direction indications belong to the fixture PHY boundary.
module usb20_hs_hub_port #(
    parameter int PORT_NO=1,parameter int unsigned TIMEOUT_BITS=0,
    parameter bit STREAM_ISO=1,parameter bit FORWARD_SOF=1)
    (usb20_responder_if hub,input logic fs_bit_clk,
     input wire device_present,upstream_dp,upstream_dm,upstream_oe,
     input wire device_dp,device_dm,device_oe,
     output wire down_dp,down_dm,down_oe,reset_probe,
     output wire return_dp,return_dm,return_oe);
  wire port_dp,port_dm,port_oe;
  wire [2:0] test_mode=hub.port_test_mode[PORT_NO];
  wire test_force=hub.rst_n===1 && hub.high_speed && hub.port_powered[PORT_NO] && test_mode==5;
  usb20_if test_bus(hub.clk,hub.rst_n);
  assign test_bus.dp_in=device_dp;
  assign test_bus.dm_in=device_dm;
  initial begin
    forever begin
      bit [2:0] selected;
      test_bus.idle();
      wait(hub.rst_n===1 && test_mode inside {[1:4]});
      selected=test_mode;
      fork
        test_bus.run_hs_test_mode(selected,0);
        wait(hub.rst_n!==1 || test_mode!=selected);
      join_any
      disable fork;
    end
  end
  wire native_enabled=hub.rst_n===1 && hub.split_hub && hub.high_speed &&
      hub.port_powered[PORT_NO] && hub.port_connected[PORT_NO] &&
      hub.port_high_speed[PORT_NO] && !hub.port_disabled[PORT_NO] &&
      !hub.port_suspended[PORT_NO] && !hub.port_l1[PORT_NO] && !hub.port_l1_busy[PORT_NO] &&
      !hub.port_resuming[PORT_NO] &&
      !hub.port_resetting[PORT_NO] && !hub.hs_suspended &&
      !(hub.hub_lpm_enable && (hub.lpm_entry_pending || hub.lpm_asleep)) &&
      test_mode==0 && device_present===1'b1;
  wire forward_native=(native_enabled && device_oe===1'b0 || test_force) &&
                      upstream_oe===1'b1;

  usb20_tt_port #(.PORT_NO(PORT_NO),.TIMEOUT_BITS(TIMEOUT_BITS),
      .STREAM_ISO(STREAM_ISO),.FORWARD_SOF(FORWARD_SOF),.AUTO_SPEED(1),.HS_CAPABLE(1))
      port_controller(hub,fs_bit_clk,device_dp,device_dm,port_dp,port_dm,port_oe);

  assign hub.port_hs_present[PORT_NO]=device_present;
  assign hub.port_test_capable[PORT_NO]=1'b1;
  assign hub.port_repeater_nonidle[PORT_NO]=native_enabled && !port_oe &&
      device_oe===1'b1 && {device_dp,device_dm}!==2'b00;
  assign reset_probe=port_controller.bus.hs_reset_probe;
  assign down_oe=(test_mode inside {[1:4]}) ? test_bus.oe : (port_oe || forward_native);
  assign down_dp=test_bus.oe?test_bus.dp_out:port_oe?port_dp:upstream_dp;
  assign down_dm=test_bus.oe?test_bus.dm_out:port_oe?port_dm:upstream_dm;
  assign hub.repeater_request[PORT_NO]=native_enabled && !port_oe && device_oe===1'b1;
  assign hub.repeater_return_driving[PORT_NO]=return_oe;
  assign return_oe=hub.repeater_owner==PORT_NO && !hub.repeater_return_cutoff &&
                   hub.repeater_request[PORT_NO] &&
                   upstream_oe===1'b0 && hub.oe===1'b0;
  assign return_dp=device_dp;
  assign return_dm=device_dm;
endmodule


// The FS upstream segment uses full-speed polarity for both packet rates.
module usb20_fs_hub_port #(
    parameter int PORT_NO=1,parameter bit FORWARD_SOF=1)
    (usb20_responder_if hub,input logic fs_bit_clk,
     input wire upstream_dp,upstream_dm,upstream_oe,
     input wire device_dp,device_dm,device_oe,
     output wire down_dp,down_dm,down_oe,return_dp,return_dm,return_oe);
  wire port_dp,port_dm,port_oe;
  wire low_speed=hub.port_low_speed[PORT_NO];
  wire enabled=hub.rst_n===1 && hub.fs_repeater_enable && !hub.high_speed &&
      hub.port_powered[PORT_NO] && hub.port_connected[PORT_NO] &&
      !hub.port_disabled[PORT_NO] && !hub.port_suspended[PORT_NO] &&
      !hub.port_l1[PORT_NO] && !hub.port_l1_busy[PORT_NO] &&
      !hub.port_resuming[PORT_NO] && !hub.port_resetting[PORT_NO] &&
      !(hub.hub_lpm_enable && (hub.lpm_entry_pending || hub.lpm_asleep));
  wire pre_setup=hub.fs_pre_active && !hub.fs_pre_payload;
  wire forward_host=enabled && device_oe===1'b0 &&
      !(hub.hub_global_resume_enable && hub.fs_suspended) &&
      (pre_setup || (upstream_oe===1'b1 && (!low_speed || hub.fs_pre_payload)));
  wire forward_dp=pre_setup?1'b1:upstream_dp;
  wire forward_dm=pre_setup?1'b0:upstream_dm;

  usb20_tt_port #(.PORT_NO(PORT_NO),.AUTO_SPEED(1),.STREAM_ISO(0),.FORWARD_SOF(FORWARD_SOF))
      port_controller(hub,fs_bit_clk,device_dp,device_dm,port_dp,port_dm,port_oe);

  assign down_oe=port_oe || forward_host;
  assign down_dp=port_oe?port_dp:low_speed?forward_dm:forward_dp;
  assign down_dm=port_oe?port_dm:low_speed?forward_dp:forward_dm;
  assign hub.repeater_request[PORT_NO]=enabled && !port_oe && !hub.fs_suspended &&
      device_oe===1'b1;
  assign hub.repeater_return_driving[PORT_NO]=return_oe;
  wire [1:0] device_line={device_dp,device_dm};
  wire [1:0] device_idle=low_speed?2'b01:2'b10;
  logic [1:0] last_device_line;
  bit downstream_eop_complete;
  realtime downstream_se0_since;
  always @(device_line or device_idle or device_oe or negedge hub.rst_n) begin
    if(hub.rst_n!==1 || device_oe!==1'b1) begin
      last_device_line=device_idle;
      downstream_eop_complete=0;
    end else begin
      if(device_line===2'b00 && last_device_line!==2'b00)
        downstream_se0_since=$realtime;
      if(device_line===device_idle && last_device_line===2'b00)
        downstream_eop_complete=$realtime-downstream_se0_since>=80ns;
      else if(device_line!==device_idle) downstream_eop_complete=0;
      last_device_line=device_line;
    end
  end
  assign hub.port_repeater_nonidle[PORT_NO]=hub.repeater_request[PORT_NO] &&
      !downstream_eop_complete;
  assign return_oe=hub.repeater_owner==PORT_NO && !hub.repeater_return_cutoff &&
                   hub.repeater_request[PORT_NO] &&
                   upstream_oe===1'b0 && hub.oe===1'b0 && !hub.fs_suspended;
  assign return_dp=low_speed?device_dm:device_dp;
  assign return_dm=low_speed?device_dp:device_dm;
  assign hub.fs_ls_returning[PORT_NO]=return_oe && low_speed;
endmodule
