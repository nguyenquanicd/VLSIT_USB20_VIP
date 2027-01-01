// SPDX-License-Identifier: Apache-2.0
// New object per observation. No dependency on the driver or sequence item.
class usb20_transfer extends uvm_sequence_item;
  time started,finished;
  bit aborted_by_reset,malformed;
  longint unsigned start_cycle;
  logic [31:0] words[$];
  logic [3:0] pid;
  logic [6:0] address;
  logic [3:0] endpoint;
  logic [10:0] frame_number;
  logic [18:0] split_token;
  logic [15:0] crc;
  bit high_speed,low_speed;
  bit driven,extended_token;
  string reason;
  `uvm_object_utils(usb20_transfer)
  virtual function void do_copy(uvm_object rhs);
    usb20_transfer source;
    if(!$cast(source,rhs) || source==null) begin
      `uvm_fatal("COPY","Unexpected transaction type")
      return;
    end
    super.do_copy(rhs);
    started=source.started;
    finished=source.finished;
    aborted_by_reset=source.aborted_by_reset;
    malformed=source.malformed;
    start_cycle=source.start_cycle;
    words=source.words;
    pid=source.pid;
    address=source.address;
    endpoint=source.endpoint;
    frame_number=source.frame_number;
    split_token=source.split_token;
    crc=source.crc;
    high_speed=source.high_speed; low_speed=source.low_speed;
    driven=source.driven; extended_token=source.extended_token;
    reason=source.reason;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_transfer other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(words!==other.words) return 0;
    if(pid!==other.pid) return 0;
    if(address!==other.address) return 0;
    if(endpoint!==other.endpoint) return 0;
    if(frame_number!==other.frame_number) return 0;
    if(split_token!==other.split_token) return 0;
    if(crc!==other.crc) return 0;
    if(high_speed!==other.high_speed || low_speed!==other.low_speed) return 0;
    if(driven!==other.driven || extended_token!=other.extended_token) return 0;
    return 1;
  endfunction
  virtual function string convert2string();
    string text; text="usb20_transfer";
    text={text,$sformatf(" started=%0h",started)};
    text={text,$sformatf(" finished=%0h",finished)};
    text={text,$sformatf(" aborted_by_reset=%0h",aborted_by_reset)};
    text={text,$sformatf(" malformed=%0h",malformed)};
    text={text,$sformatf(" start_cycle=%0h",start_cycle)};
    foreach(words[i]) text={text,$sformatf(" words[%0d]=%0h",i,words[i])};
    text={text,$sformatf(" pid=%0h",pid)};
    text={text,$sformatf(" address=%0h",address)};
    text={text,$sformatf(" endpoint=%0h",endpoint)};
    text={text,$sformatf(" frame_number=%0h",frame_number)};
    text={text,$sformatf(" split_token=%0h",split_token)};
    text={text,$sformatf(" crc=%0h",crc)};
    text={text,$sformatf(" high_speed=%0h low_speed=%0h",high_speed,low_speed)};
    text={text,$sformatf(" driven=%0h extended_token=%0b",driven,extended_token)};
    text={text," ",reason};
    return text;
  endfunction
  virtual function void do_record(uvm_recorder recorder);
    super.do_record(recorder);
    recorder.record_field("started",started,$bits(started),UVM_HEX);
    recorder.record_field("finished",finished,$bits(finished),UVM_HEX);
    recorder.record_field("aborted_by_reset",aborted_by_reset,$bits(aborted_by_reset),UVM_HEX);
    recorder.record_field("malformed",malformed,$bits(malformed),UVM_HEX);
    recorder.record_field("start_cycle",start_cycle,$bits(start_cycle),UVM_HEX);
    foreach(words[i]) recorder.record_field($sformatf("words[%0d]",i),words[i],$bits(words[i]),UVM_HEX);
    recorder.record_field("pid",pid,$bits(pid),UVM_HEX);
    recorder.record_field("address",address,$bits(address),UVM_HEX);
    recorder.record_field("endpoint",endpoint,$bits(endpoint),UVM_HEX);
    recorder.record_field("frame_number",frame_number,$bits(frame_number),UVM_HEX);
    recorder.record_field("split_token",split_token,$bits(split_token),UVM_HEX);
    recorder.record_field("crc",crc,$bits(crc),UVM_HEX);
    recorder.record_field("high_speed",high_speed,$bits(high_speed),UVM_HEX);
    recorder.record_field("low_speed",low_speed,1,UVM_BIN);
    recorder.record_field("driven",driven,$bits(driven),UVM_HEX);
    recorder.record_field("extended_token",extended_token,1,UVM_BIN);
    recorder.record_string("reason",reason);
  endfunction
  function new(string name="usb20_transfer");
    super.new(name); started=$time;
  endfunction
endclass

class usb20_bulk_event extends uvm_sequence_item;
  bit [6:0] address;
  bit [3:0] endpoint,token,data_pid,response_pid;
  bit accepted,duplicate,malformed;
  logic [31:0] bytes[$];
  time started,finished;
  `uvm_object_utils_begin(usb20_bulk_event)
    `uvm_field_int(address,UVM_DEFAULT)
    `uvm_field_int(endpoint,UVM_DEFAULT)
    `uvm_field_int(token,UVM_DEFAULT)
    `uvm_field_int(data_pid,UVM_DEFAULT)
    `uvm_field_int(response_pid,UVM_DEFAULT)
    `uvm_field_int(accepted,UVM_DEFAULT)
    `uvm_field_int(duplicate,UVM_DEFAULT)
    `uvm_field_int(malformed,UVM_DEFAULT)
    `uvm_field_queue_int(bytes,UVM_DEFAULT)
    `uvm_field_int(started,UVM_DEFAULT | UVM_NOCOMPARE)
    `uvm_field_int(finished,UVM_DEFAULT | UVM_NOCOMPARE)
  `uvm_object_utils_end
  function new(string name="usb20_bulk_event");
    super.new(name);
  endfunction
endclass


class usb20_synch_frame_event extends uvm_sequence_item;
  bit [6:0] address;
  bit [7:0] endpoint_address;
  bit [10:0] frame_number;
  `uvm_object_utils_begin(usb20_synch_frame_event)
    `uvm_field_int(address,UVM_DEFAULT)
    `uvm_field_int(endpoint_address,UVM_DEFAULT)
    `uvm_field_int(frame_number,UVM_DEFAULT)
  `uvm_object_utils_end
  function new(string name="usb20_synch_frame_event");
    super.new(name);
  endfunction
endclass

class usb20_lpm_event extends uvm_sequence_item;
  bit [6:0] address;
  bit [3:0] endpoint,response_pid;
  usb20_chk_pkg::lpm_attributes_t attributes;
  time started,finished;
  bit high_speed,low_speed,has_attributes,has_response,malformed,timed_out,aborted_by_reset;
  `uvm_object_utils_begin(usb20_lpm_event)
    `uvm_field_int(address,UVM_DEFAULT)
    `uvm_field_int(endpoint,UVM_DEFAULT)
    `uvm_field_int(response_pid,UVM_DEFAULT)
    `uvm_field_int(attributes,UVM_DEFAULT)
    `uvm_field_int(started,UVM_DEFAULT)
    `uvm_field_int(finished,UVM_DEFAULT)
    `uvm_field_int(high_speed,UVM_DEFAULT)
    `uvm_field_int(low_speed,UVM_DEFAULT)
    `uvm_field_int(has_attributes,UVM_DEFAULT)
    `uvm_field_int(has_response,UVM_DEFAULT)
    `uvm_field_int(malformed,UVM_DEFAULT)
    `uvm_field_int(timed_out,UVM_DEFAULT)
    `uvm_field_int(aborted_by_reset,UVM_DEFAULT)
  `uvm_object_utils_end
  function new(string name="usb20_lpm_event");
    super.new(name);
  endfunction
endclass

class usb20_monitor extends uvm_monitor;
  `uvm_component_utils(usb20_monitor)
  usb20_cfg cfg;
  uvm_analysis_port #(usb20_sample) samples;
  typedef usb20_transfer transfer_t;
  uvm_analysis_port #(transfer_t) transfers,internal_ap;
  uvm_analysis_port #(usb20_bulk_event) bulk_events;
  uvm_analysis_port #(usb20_synch_frame_event) synch_frames;
  uvm_analysis_port #(usb20_lpm_event) lpm_events;
  usb20_lpm_event pending_lpm;
  bit lpm_token_driven;
  longint unsigned lpm_cycle;
  usb20_bulk_event transaction;
  bit expected_toggle[bit [11:0]];
  bit ignore_split;
  longint unsigned token_cycle,cycle_count;
  function void reset_pipe(bit [6:0] address,bit [3:0] endpoint,bit rd);
    expected_toggle.delete({address,endpoint,rd});
  endfunction
  function void finish_bulk(bit invalid);
    if(transaction==null) return;
    transaction.malformed|=invalid;
    transaction.finished=$time;
    if(cfg.en_monitor_ap) bulk_events.write(transaction);
    transaction=null;
  endfunction
  // Track successful SET_CONFIGURATION and endpoint CLEAR_FEATURE
  // transfers separately for each device. A new SETUP supersedes old state.
  usb20_service_types::interface_map interfaces[bit [6:0]];
  function bit register_configuration(bit [6:0] addr,logic [31:0] bytes[$]);
    usb20_service_types::interface_map m;
    if(interfaces.exists(addr)) m=interfaces[addr]; else m=new();
    if(!m.install(bytes)) return 0;
    interfaces[addr]=m;
    return 1;
  endfunction
  typedef struct packed {bit alt_change; bit [7:0] num,value; bit config_change,rd; bit [3:0] ep;} toggle_action_t;
  toggle_action_t staged[bit[6:0]],action;
  bit [6:0] control_address;
  int control_step;
  function void observe_control(transfer_t pkt);
    if(pkt.pid inside {1,4,5,8,9,13}) begin
      control_step=0;
      if(pkt.endpoint || ignore_split) return;
      control_address=pkt.address;
      if(pkt.pid==13) begin
        staged.delete(control_address); control_step=1;
      end else if(pkt.pid==9 && staged.exists(control_address)) control_step=3;
      return;
    end
    case(control_step)
      1: begin
        control_step=0;
        if(pkt.pid!=3 || pkt.words.size()!=8 || pkt.words[6] || pkt.words[7]) return;
        action='0;
        action.value=pkt.words[2]; action.num=pkt.words[4];
        if(pkt.words[0]==0 && pkt.words[1]==9) action.config_change=1;
        else if(pkt.words[0]==1 && pkt.words[1]==11 && !pkt.words[3] && !pkt.words[5])
          action.alt_change=1;
        else if(pkt.words[0]==2 && pkt.words[1]==1 && !pkt.words[2] &&
                !pkt.words[3] && !pkt.words[4][6:4] && !pkt.words[5]) begin
          action.ep=pkt.words[4][3:0]; action.rd=pkt.words[4][7];
        end else return;
        control_step=2;
      end
      2: begin
        if(pkt.pid==2) staged[control_address]=action;
        control_step=0;
      end
      3: begin
        control_step=(pkt.pid==11 && !pkt.words.size())?4:0;
        if(pkt.pid==14) staged.delete(control_address);
      end
      4: begin
        if(pkt.pid==2) begin
          action=staged[control_address];
          if(action.alt_change) begin
            if(interfaces.exists(control_address)) begin
              bit [31:0] changed;
              changed=interfaces[control_address].switch_to(action.num,action.value);
              for(int i=1;i<16;i++) begin
                if(changed[i]) reset_pipe(control_address,i,0);
                if(changed[16+i]) reset_pipe(control_address,i,1);
              end
            end
          end else if(action.config_change) begin
            if(interfaces.exists(control_address)) interfaces[control_address].configure(action.value);
            for(int i=1;i<16;i++) begin
              reset_pipe(control_address,i,0); reset_pipe(control_address,i,1);
            end
          end else reset_pipe(control_address,action.ep,action.rd);
          staged.delete(control_address);
        end
        control_step=0;
      end
      default: control_step=0;
    endcase
  endfunction
  typedef enum {SYNC_IDLE,SYNC_SETUP_DATA,SYNC_SETUP_ACK,SYNC_IN_DATA,SYNC_IN_ACK,
                SYNC_OUT_DATA,SYNC_OUT_ACK} sync_step_t;
  sync_step_t synch_step=SYNC_IDLE;
  bit [6:0] synch_address;
  bit [7:0] synch_endpoint;
  bit [10:0] synch_reply;
  usb20_synch_frame_event synch_pending[bit [6:0]];
  bit synch_data_acked[bit [6:0]];

  function void observe_synch_frame(transfer_t pkt);
    if(pkt.malformed || pkt.aborted_by_reset) begin
      synch_step=SYNC_IDLE;
      return;
    end
    if(pkt.pid==5) return;
    if(pkt.pid inside {1,4,8,9,13}) begin
      synch_step=SYNC_IDLE;
      if(pkt.pid==8 || pkt.endpoint || ignore_split) return;
      synch_address=pkt.address;
      if(pkt.pid==13) begin
        synch_pending.delete(synch_address);
        synch_data_acked.delete(synch_address);
        synch_step=SYNC_SETUP_DATA;
      end else if(synch_pending.exists(synch_address)) begin
        if(pkt.pid==9) synch_step=SYNC_IN_DATA;
        else if(pkt.pid==1 && synch_data_acked[synch_address])
          synch_step=SYNC_OUT_DATA;
      end
      return;
    end
    case(synch_step)
      SYNC_SETUP_DATA: begin
        synch_step=SYNC_IDLE;
        if(pkt.pid==3 && pkt.words.size()==8 &&
           pkt.words[0]===32'h82 && pkt.words[1]===32'h0c &&
           pkt.words[2]===0 && pkt.words[3]===0 && pkt.words[5]===0 &&
           pkt.words[6]===2 && pkt.words[7]===0 &&
           !$isunknown(pkt.words[4]) && (pkt.words[4] & 32'hffff_ff70)==0 &&
           pkt.words[4][3:0]!=0) begin
          synch_endpoint=pkt.words[4][7:0];
          synch_step=SYNC_SETUP_ACK;
        end
      end
      SYNC_SETUP_ACK: begin
        if(pkt.pid==2) begin
          usb20_synch_frame_event entry;
          entry=usb20_synch_frame_event::type_id::create("synch_frame");
          entry.address=synch_address;
          entry.endpoint_address=synch_endpoint;
          synch_pending[synch_address]=entry;
          synch_data_acked[synch_address]=0;
        end
        synch_step=SYNC_IDLE;
      end
      SYNC_IN_DATA: begin
        synch_step=SYNC_IDLE;
        if(pkt.pid==11 && pkt.words.size()==2 && !$isunknown({pkt.words[0],pkt.words[1]}) &&
           pkt.words[0]<=255 && pkt.words[1]<=7) begin
          synch_reply={pkt.words[1][2:0],pkt.words[0][7:0]};
          synch_step=SYNC_IN_ACK;
        end else if(pkt.pid==14) begin
          synch_pending.delete(synch_address);
          synch_data_acked.delete(synch_address);
        end
      end
      SYNC_IN_ACK: begin
        if(pkt.pid==2) begin
          synch_pending[synch_address].frame_number=synch_reply;
          synch_data_acked[synch_address]=1;
        end
        synch_step=SYNC_IDLE;
      end
      SYNC_OUT_DATA: synch_step=(pkt.pid==11 && !pkt.words.size())?SYNC_OUT_ACK:SYNC_IDLE;
      SYNC_OUT_ACK: begin
        if(pkt.pid==2 && cfg.en_monitor_ap)
          synch_frames.write(synch_pending[synch_address]);
        if(pkt.pid inside {2,14}) begin
          synch_pending.delete(synch_address);
          synch_data_acked.delete(synch_address);
        end
        synch_step=SYNC_IDLE;
      end
      default: ;
    endcase
  endfunction

  function void finish_lpm(input bit invalid,input bit expired=0,input bit reset=0);
    usb20_lpm_event event_data;
    if(pending_lpm==null) return;
    event_data=pending_lpm;
    pending_lpm=null;
    event_data.malformed=invalid;
    event_data.timed_out=expired;
    event_data.aborted_by_reset=reset;
    event_data.finished=$time;
    if(cfg.en_monitor_ap) lpm_events.write(event_data);
  endfunction

  function bit observe_lpm(transfer_t pkt);
    if(!cfg.monitor_lpm) return 0;
    if(pending_lpm!=null && pkt.aborted_by_reset) begin
      finish_lpm(0,0,1);
      return 0;
    end
    if(pkt.extended_token) begin
      if(pending_lpm==null) return 1;
      if(pkt.malformed || pkt.driven!=lpm_token_driven ||
         pkt.high_speed!=pending_lpm.high_speed || pkt.low_speed!=pending_lpm.low_speed)
        finish_lpm(1);
      else begin
        pending_lpm.attributes=usb20_chk_pkg::lpm_attributes_t'(pkt.frame_number);
        pending_lpm.has_attributes=1;
        lpm_cycle=cycle_count;
      end
      return 1;
    end
    if(pending_lpm!=null) begin
      if(!pkt.malformed && pending_lpm.has_attributes &&
         pkt.high_speed==pending_lpm.high_speed && pkt.low_speed==pending_lpm.low_speed &&
         (pkt.pid inside {2,6,14})) begin
        pending_lpm.has_response=1;
        pending_lpm.response_pid=pkt.pid;
        finish_lpm(0);
        return 1;
      end
      finish_lpm(1);
    end
    if(pkt.pid!==usb20_chk_pkg::EXT_PID || pkt.malformed || pkt.aborted_by_reset) return 0;
    finish_bulk(1); control_step=0; synch_step=SYNC_IDLE; ignore_split=0;
    pending_lpm=usb20_lpm_event::type_id::create("lpm");
    pending_lpm.address=pkt.address;
    pending_lpm.endpoint=pkt.endpoint;
    pending_lpm.high_speed=pkt.high_speed; pending_lpm.low_speed=pkt.low_speed;
    pending_lpm.started=pkt.started;
    lpm_token_driven=pkt.driven;
    lpm_cycle=cycle_count;
    return 1;
  endfunction

  function void observe_bulk(transfer_t pkt);
    bit [11:0] key;
    bit rd,expected;
    observe_synch_frame(pkt);
    if(pkt.aborted_by_reset || pkt.malformed) begin
      control_step=0; ignore_split=0; finish_bulk(1); return;
    end
    observe_control(pkt);
    if(pkt.pid inside {1,4,5,8,9,13}) begin
      finish_bulk(1);
      if(pkt.pid==8) begin ignore_split=1; return; end
      if(ignore_split) begin ignore_split=0; return; end
      if(!(pkt.pid inside {1,4,9}) || !pkt.endpoint) return;
      if(interfaces.exists(pkt.address)) begin
        if(!interfaces[pkt.address].active.bulk[{(pkt.pid==9),pkt.endpoint}]) return;
      end else if(
         !(pkt.pid==9?cfg.bulk_in_mask[pkt.endpoint]:cfg.bulk_out_mask[pkt.endpoint])) return;
      transaction=usb20_bulk_event::type_id::create("bulk");
      transaction.token=pkt.pid; transaction.address=pkt.address;
      transaction.endpoint=pkt.endpoint; transaction.started=pkt.started;
      token_cycle=cycle_count;
      return;
    end
    if(transaction==null) return;
    rd=transaction.token==9;
    key={transaction.address,transaction.endpoint,rd};
    expected=expected_toggle.exists(key)?expected_toggle[key]:0;
    if(pkt.pid inside {3,11}) begin
      if(transaction.token==4 || transaction.data_pid!=0) begin finish_bulk(1); return; end
      transaction.data_pid=pkt.pid; transaction.bytes=pkt.words;
      return;
    end
    transaction.response_pid=pkt.pid;
    case(transaction.token)
      4: transaction.malformed=!pkt.high_speed || !(pkt.pid inside {2,10,14});
      9: transaction.malformed=transaction.data_pid?pkt.pid!=2:!(pkt.pid inside {10,14});
      1: transaction.malformed=!transaction.data_pid ||
           (!(pkt.pid inside {2,10,14}) && !(pkt.high_speed && pkt.pid==6));
    endcase
    if(!transaction.malformed && transaction.data_pid && (pkt.pid inside {2,6})) begin
      transaction.duplicate=transaction.data_pid!=(expected?11:3);
      transaction.accepted=!transaction.duplicate;
      if(transaction.accepted) expected_toggle[key]=!expected;
    end
    finish_bulk(0);
  endfunction
  uvm_analysis_port #(int unsigned) outstanding_ap;
  bit in_reset=1;
  int unsigned outstanding;
  protected transfer_t active_items[$];
  protected uvm_phase current_phase;
  function transfer_t begin_transfer(string label);
    transfer_t item;
    item=transfer_t::type_id::create(label);
    item.start_cycle=cycle_count;
    if(!outstanding) current_phase.raise_objection(this,"receiving");
    active_items.push_back(item);
    outstanding=active_items.size(); outstanding_ap.write(outstanding);
    return item;
  endfunction
  virtual function void post_observe(transfer_t item);
  endfunction
  function void publish(transfer_t item);
    int index;
    index=-1;
    foreach(active_items[j]) if(active_items[j]==item) begin index=j; break; end
    if(index<0) return;
    active_items.delete(index);
    item.finished=$time; outstanding=active_items.size();
    if(item.aborted_by_reset) item.reason="reset";
    else if(item.malformed && !item.reason.len()) item.reason="framing";
    if(!observe_lpm(item)) observe_bulk(item);
    internal_ap.write(item);
    post_observe(item);
    if(cfg.trace_en) `uvm_info("OBSERVED",item.convert2string(),UVM_MEDIUM)
    if(cfg.en_monitor_ap) transfers.write(item);
    outstanding_ap.write(outstanding);
    if(!outstanding) current_phase.drop_objection(this,"received");
  endfunction
  function void terminate_partial(bit reset,string reason="framing");
    while(active_items.size()) begin
      transfer_t partial;
      partial=active_items[0]; partial.aborted_by_reset=reset; partial.malformed=!reset; partial.reason=reason;
      publish(partial);
    end
    flush_decoder();
  endfunction
  function new(string name,uvm_component parent);
    super.new(name,parent); transfers=new("transfers",this);
    internal_ap=new("internal_ap",this);
    bulk_events=new("bulk_events",this);
    synch_frames=new("synch_frames",this);
    lpm_events=new("lpm_events",this);
    outstanding_ap=new("outstanding_ap",this); samples=new("samples",this);
  endfunction
  task run_phase(uvm_phase phase);
    usb20_sample pkt;
    current_phase=phase;
    if(cfg.drain_time_ns) phase.phase_done.set_drain_time(this,cfg.drain_time_ns*1ns);
    flush_decoder();
    forever begin
      @(cfg.vif.mon);
      cycle_count++;
      if(cfg.vif.mon.rst_n!==1) begin
        if(!in_reset) begin
          terminate_partial(1); finish_bulk(1); finish_lpm(0,0,1);
          expected_toggle.delete(); ignore_split=0;
          staged.delete(); control_step=0;
          synch_pending.delete(); synch_data_acked.delete(); synch_step=SYNC_IDLE;
          foreach(interfaces[a]) interfaces[a].configure(0);
        end
        in_reset=1; continue;
      end
      in_reset=0;
      if(pending_lpm!=null && frame==null &&
         cycle_count-lpm_cycle>(cfg.lpm_gap_ticks ? cfg.lpm_gap_ticks :
                                (pending_lpm.high_speed ? usb20_chk_pkg::LPM_HS_RESPONSE_TICKS :
                                                          usb20_chk_pkg::LPM_FS_RESPONSE_TICKS)))
        finish_lpm(0,1);
      if(transaction!=null && cfg.decode_limit && cycle_count-token_cycle>=cfg.decode_limit)
        finish_bulk(1);
      if(cfg.decode_limit && active_items.size() &&
         cycle_count-active_items[0].start_cycle>=cfg.decode_limit)
        terminate_partial(0,"timeout");
      pkt=usb20_sample::type_id::create("pkt");
      pkt.stamp=$time;
      pkt.dp_out=cfg.vif.mon.dp_out;
      pkt.dm_out=cfg.vif.mon.dm_out;
      pkt.oe=cfg.vif.mon.oe;
      pkt.dp_in=cfg.vif.mon.dp_in;
      pkt.dm_in=cfg.vif.mon.dm_in;
      decode_step(pkt);
      samples.write(pkt);
    end
  endtask

  transfer_t frame;
  logic last_dp;
  bit bits[$];
  int zeros;
  function void flush_decoder();
    frame=null; bits.delete(); zeros=0;
  endfunction

  function bit valid_crc(input bit decoded[$],input int width);
    bit [15:0] crc,polynomial;
    bit feedback;
    crc=width==5?16'h001f:16'hffff;
    polynomial=width==5?16'h0014:16'ha001;
    for(int i=8;i<decoded.size()-width;i++) begin
      feedback=crc[0]^decoded[i]; crc>>=1;
      if(feedback) crc^=polynomial;
    end
    for(int i=0;i<width;i++) if(decoded[decoded.size()-width+i]==crc[i]) return 0;
    return 1;
  endfunction
  function void finish_packet();
    bit decoded[$];
    int sync_bits,eop,ones,n;
    logic [7:0] pid_byte;
    bit ext_prefix,token_crc;
    sync_bits=0; eop=0; ones=0; token_crc=0;
    while(sync_bits<bits.size() && !bits[sync_bits]) sync_bits++;
    if(frame.high_speed) begin
      eop=1;
      while(eop<bits.size() && bits[bits.size()-eop]) eop++;
      if(!(eop inside {8,40}) || sync_bits<11 || sync_bits>31) frame.malformed=1;
    end else if(sync_bits!=7) frame.malformed=1;
    for(int j=sync_bits;j<bits.size()-eop;j++) begin
      if(ones==6) begin
        if(bits[j]) frame.malformed=1;
        ones=0;
      end else begin
        if(j!=sync_bits) decoded.push_back(bits[j]);
        ones=bits[j]?ones+1:0;
      end
    end
    n=decoded.size();
    if(n<8 || n%8 || ones==6) frame.malformed=1;
    else begin
      for(int k=0;k<8;k++) pid_byte[k]=decoded[k];
      frame.pid=pid_byte[3:0]; frame.crc=0;
      ext_prefix=cfg.monitor_lpm && frame.pid==usb20_chk_pkg::EXT_PID;
      frame.extended_token=pending_lpm!=null && !pending_lpm.has_attributes &&
        n==24 && !(frame.pid inside {0,1,4,5,8,9,12,13});
      if(!frame.high_speed && (frame.pid inside {4,6,7,8,15}) &&
         !frame.extended_token &&
         !(frame.pid==6 && pending_lpm!=null && pending_lpm.has_attributes))
        frame.malformed=1;
      if(pid_byte[7:4]!=~frame.pid || (frame.high_speed && (frame.pid==5)!=(eop==40)))
        frame.malformed=1;
      if(ext_prefix || frame.extended_token) begin
        if(n!=24) frame.malformed=1;
        else begin
          for(int k=0;k<11;k++) frame.frame_number[k]=decoded[8+k];
          for(int k=0;k<5;k++) frame.crc[k]=decoded[19+k];
          token_crc=1;
          if(ext_prefix) begin
            frame.address=frame.frame_number[6:0];
            frame.endpoint=frame.frame_number[10:7];
            if(frame.endpoint!=0) frame.malformed=1;
          end else if(frame.pid!=usb20_chk_pkg::LPM_SUBPID) frame.malformed=1;
        end
      end else if(frame.pid[1:0]==3 && n>=24) begin
        for(int k=8;k<n-16;k++) begin
          if(k%8==0) frame.words.push_back(0);
          frame.words[$][k%8]=decoded[k];
        end
        for(int k=0;k<16;k++) frame.crc[k]=decoded[n-16+k];
      end else if((frame.pid[1:0]==1 || frame.pid==4) && n==24) begin
        for(int k=0;k<11;k++) frame.frame_number[k]=decoded[8+k];
        frame.address=frame.frame_number[6:0]; frame.endpoint=frame.frame_number[10:7];
        for(int k=0;k<5;k++) frame.crc[k]=decoded[19+k];
      end else if(frame.pid==8 && n==32) begin
        for(int k=0;k<19;k++) frame.split_token[k]=decoded[8+k];
        for(int k=0;k<5;k++) frame.crc[k]=decoded[27+k];
      end else if(n!=8 || !(frame.pid inside {2,6,10,12,14})) frame.malformed=1;
      if((token_crc && !valid_crc(decoded,5)) ||
         (!frame.extended_token && frame.pid[1:0]==3 && n>=24 && !valid_crc(decoded,16)) ||
         (n==24 && (frame.pid[1:0]==1 || frame.pid==4) && !valid_crc(decoded,5)) ||
         (n==32 && frame.pid==8 && !valid_crc(decoded,5))) begin
        frame.malformed=1; frame.reason="CRC mismatch";
      end
    end
    publish(frame); frame=null; bits.delete(); zeros=0;
  endfunction
  function void decode_step(usb20_sample p);

    logic dp,dm;
    if(p.oe===1) {dp,dm}={p.dp_out,p.dm_out};
    else if(cfg.monitor_swap_ls_input) {dp,dm}={p.dm_in,p.dp_in};
    else {dp,dm}={p.dp_in,p.dm_in};
    if(frame==null) begin
      if({dp,dm}!==2'b01) return;
      frame=begin_transfer("packet");
      frame.high_speed=cfg.monitor_hs; frame.low_speed=cfg.monitor_low_speed;
      frame.driven=p.oe===1;
      last_dp=1; bits.delete(); zeros=0;
    end
    if({dp,dm}===0) begin
      zeros++;
      if(frame.high_speed) finish_packet();
    end else if(zeros) begin
      if(zeros!=2 || {dp,dm}!==2'b10) frame.malformed=1;
      finish_packet();
    end else if($isunknown({dp,dm}) || dp==dm || bits.size()>9800) terminate_partial(0);
    else begin
      bits.push_back(dp==last_dp); last_dp=dp;
    end
  endfunction
endclass
