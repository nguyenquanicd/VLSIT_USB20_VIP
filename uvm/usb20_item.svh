class usb20_item extends uvm_sequence_item;
  `uvm_object_utils(usb20_item)
  rand bit [3:0] pid;
  rand bit [6:0] addr;
  rand bit [3:0] ep;
  logic [31:0] result;
  typedef enum {NO_FAULT,UNKNOWN_DP} injection_e;
   injection_e inj=NO_FAULT;
   string exp_chk_id;
   bit aborted;
  bit extended_mode;
  bit capture;
  logic [31:0] words[$], masks[$], responses[$];
  int unsigned status;
  int unsigned opt_pid = 3;
  int unsigned opt_addr = 0;
  int unsigned opt_ep = 0;
  int unsigned opt_frame_number = 0;
  int unsigned opt_reset_bits = 0;
  typedef enum {OK,ERROR,ABORTED_BY_RESET,TIMEOUT} completion_e;
  completion_e completion;
  time started,finished;
  constraint legal_request { pid inside {1,2,6,9,10,13,14}; }
  virtual function void do_copy(uvm_object rhs);
    usb20_item source;
    if(!$cast(source,rhs) || source==null) begin
      `uvm_fatal("COPY","Unexpected transaction type")
      return;
    end
    super.do_copy(rhs);
    inj=source.inj; exp_chk_id=source.exp_chk_id;
    pid=source.pid;
    addr=source.addr;
    ep=source.ep;
    result=source.result;
    aborted=source.aborted;
    extended_mode=source.extended_mode;
    capture=source.capture;
    words=source.words;
    masks=source.masks;
    responses=source.responses;
    status=source.status;
    opt_pid=source.opt_pid;
    opt_addr=source.opt_addr;
    opt_ep=source.opt_ep;
    opt_frame_number=source.opt_frame_number;
    opt_reset_bits=source.opt_reset_bits;
    completion=source.completion;
    started=source.started;
    finished=source.finished;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_item other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(extended_mode!=other.extended_mode) return 0;
    if(capture!==other.capture) return 0;
    if(extended_mode || capture) begin
      if(words!==other.words) return 0;
      if(masks!==other.masks) return 0;
      if(responses!==other.responses) return 0;
      if(opt_pid!==other.opt_pid) return 0;
      if(opt_addr!==other.opt_addr) return 0;
      if(opt_ep!==other.opt_ep) return 0;
      if(opt_frame_number!==other.opt_frame_number) return 0;
      if(opt_reset_bits!==other.opt_reset_bits) return 0;
    end else begin
      if(pid!==other.pid) return 0;
      if(addr!==other.addr) return 0;
      if(ep!==other.ep) return 0;
      if(result!==other.result) return 0;
    end
    return 1;
  endfunction
  virtual function string convert2string();
    string text; text="usb20_item";
    text={text,$sformatf(" pid=%0h",pid)};
    text={text,$sformatf(" addr=%0h",addr)};
    text={text,$sformatf(" ep=%0h",ep)};
    text={text,$sformatf(" result=%0h",result)};
    text={text,$sformatf(" aborted=%0h",aborted)};
    text={text,$sformatf(" extended_mode=%0h",extended_mode)};
    text={text,$sformatf(" capture=%0h",capture)};
    foreach(words[i]) text={text,$sformatf(" words[%0d]=%0h",i,words[i])};
    foreach(masks[i]) text={text,$sformatf(" masks[%0d]=%0h",i,masks[i])};
    foreach(responses[i]) text={text,$sformatf(" responses[%0d]=%0h",i,responses[i])};
    text={text,$sformatf(" status=%0h",status)};
    text={text,$sformatf(" opt_pid=%0h",opt_pid)};
    text={text,$sformatf(" opt_addr=%0h",opt_addr)};
    text={text,$sformatf(" opt_ep=%0h",opt_ep)};
    text={text,$sformatf(" opt_frame_number=%0h",opt_frame_number)};
    text={text,$sformatf(" opt_reset_bits=%0h",opt_reset_bits)};
    text={text,$sformatf(" completion=%0h",completion)};
    text={text,$sformatf(" started=%0h",started)};
    text={text,$sformatf(" finished=%0h",finished)};
    return text;
  endfunction
  virtual function void do_record(uvm_recorder recorder);
    super.do_record(recorder);
    recorder.record_field("pid",pid,$bits(pid),UVM_HEX);
    recorder.record_field("addr",addr,$bits(addr),UVM_HEX);
    recorder.record_field("ep",ep,$bits(ep),UVM_HEX);
    recorder.record_field("result",result,$bits(result),UVM_HEX);
    recorder.record_field("aborted",aborted,$bits(aborted),UVM_HEX);
    recorder.record_field("extended_mode",extended_mode,$bits(extended_mode),UVM_HEX);
    recorder.record_field("capture",capture,$bits(capture),UVM_HEX);
    foreach(words[i]) recorder.record_field($sformatf("words[%0d]",i),words[i],$bits(words[i]),UVM_HEX);
    foreach(masks[i]) recorder.record_field($sformatf("masks[%0d]",i),masks[i],$bits(masks[i]),UVM_HEX);
    foreach(responses[i]) recorder.record_field($sformatf("responses[%0d]",i),responses[i],$bits(responses[i]),UVM_HEX);
    recorder.record_field("status",status,$bits(status),UVM_HEX);
    recorder.record_field("opt_pid",opt_pid,$bits(opt_pid),UVM_HEX);
    recorder.record_field("opt_addr",opt_addr,$bits(opt_addr),UVM_HEX);
    recorder.record_field("opt_ep",opt_ep,$bits(opt_ep),UVM_HEX);
    recorder.record_field("opt_frame_number",opt_frame_number,$bits(opt_frame_number),UVM_HEX);
    recorder.record_field("opt_reset_bits",opt_reset_bits,$bits(opt_reset_bits),UVM_HEX);
    recorder.record_field("completion",completion,$bits(completion),UVM_HEX);
    recorder.record_field("started",started,$bits(started),UVM_HEX);
    recorder.record_field("finished",finished,$bits(finished),UVM_HEX);
  endfunction
  function new(string name="usb20_item");
    super.new(name);
    pid=2;
  endfunction
endclass

class usb20_sample extends uvm_sequence_item;
  `uvm_object_utils(usb20_sample)
  logic dp_out;
  logic dm_out;
  logic oe;
  logic dp_in;
  logic dm_in;
  time stamp;
  function new(string name="usb20_sample"); super.new(name); endfunction
endclass
