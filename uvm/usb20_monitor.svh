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
  bit high_speed;
  bit driven;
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
    high_speed=source.high_speed;
    driven=source.driven;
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
    if(high_speed!==other.high_speed) return 0;
    if(driven!==other.driven) return 0;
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
    text={text,$sformatf(" high_speed=%0h",high_speed)};
    text={text,$sformatf(" driven=%0h",driven)};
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
    recorder.record_field("driven",driven,$bits(driven),UVM_HEX);
    recorder.record_string("reason",reason);
  endfunction
  function new(string name="usb20_transfer");
    super.new(name); started=$time;
  endfunction
endclass

class usb20_monitor extends uvm_monitor;
  `uvm_component_utils(usb20_monitor)
  usb20_cfg cfg;
  uvm_analysis_port #(usb20_sample) samples;
  typedef usb20_transfer transfer_t;
  uvm_analysis_port #(transfer_t) transfers,internal_ap;
  uvm_analysis_port #(int unsigned) outstanding_ap;
  bit in_reset=1;
  int unsigned outstanding;
  longint unsigned cycle_count;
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
        if(!in_reset) terminate_partial(1);
        in_reset=1; continue;
      end
      in_reset=0;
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
    sync_bits=0; eop=0; ones=0;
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
      if(!frame.high_speed && frame.pid inside {4,6,7,8,15}) frame.malformed=1;
      if(pid_byte[7:4]!=~frame.pid || (frame.high_speed && (frame.pid==5)!=(eop==40)))
        frame.malformed=1;
      if(frame.pid[1:0]==3 && n>=24) begin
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
      if((frame.pid[1:0]==3 && n>=24 && !valid_crc(decoded,16)) ||
         (n==24 && (frame.pid[1:0]==1 || frame.pid==4) && !valid_crc(decoded,5)) ||
         (n==32 && frame.pid==8 && !valid_crc(decoded,5))) begin
        frame.malformed=1; frame.reason="CRC mismatch";
      end
    end
    publish(frame); frame=null; bits.delete(); zeros=0;
  endfunction
  function void decode_step(usb20_sample p);

    logic dp,dm;
    dp=p.oe===1?p.dp_out:p.dp_in;
    dm=p.oe===1?p.dm_out:p.dm_in;
    if(frame==null) begin
      if({dp,dm}!==2'b01) return;
      frame=begin_transfer("packet");
      frame.high_speed=cfg.monitor_hs; frame.driven=p.oe===1;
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
