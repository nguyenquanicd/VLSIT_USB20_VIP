class usb20_coverage extends uvm_subscriber #(usb20_sample);
  `uvm_component_utils(usb20_coverage)
  covergroup pin_cg with function sample(logic drive_bit, logic sense_bit);
    option.per_instance=1;
    drive_cp: coverpoint drive_bit;
    sense_cp: coverpoint sense_bit;
    pair: cross drive_cp,sense_cp;
  endgroup
  function new(string name,uvm_component parent);
    super.new(name,parent); pin_cg=new;
  endfunction
  function void write(usb20_sample t);
    pin_cg.sample(t.dp_out,t.dp_in);
  endfunction
endclass

class usb20_transfer_coverage extends uvm_subscriber #(usb20_transfer);
  `uvm_component_utils(usb20_transfer_coverage)
  typedef usb20_transfer item_t;
  // COV-USB20-OUTCOME
  covergroup outcomes with function sample(bit aborted,bit malformed);
    option.per_instance=1;
    reset_abort: coverpoint aborted;
    invalid_frame: coverpoint malformed;
  endgroup
  // COV-USB20-MODES
  covergroup modes with function sample(item_t x,int unsigned n);
    option.per_instance=1;
    span: coverpoint n {
      bins zero={0}; bins single={1}; bins short_block={[2:4]};
      bins medium_block={[5:16]}; bins long_block={[17:$]};
    }
    cp_pid: coverpoint x.pid { option.auto_bin_max=16; }
    cp_high_speed: coverpoint x.high_speed { option.auto_bin_max=16; }
    cp_driven: coverpoint x.driven { option.auto_bin_max=16; }
    cp_endpoint: coverpoint x.endpoint { option.auto_bin_max=16; }
    by_length: cross cp_pid,span;
    by_high_speed: cross cp_pid,cp_high_speed;
    by_driven: cross cp_pid,cp_driven;
    by_endpoint: cross cp_pid,cp_endpoint;
  endgroup
  function new(string name,uvm_component parent);
    super.new(name,parent);
    outcomes=new();
    modes=new();
  endfunction
  virtual function void write(item_t t);
    outcomes.sample(t.aborted_by_reset,t.malformed);
    if(t.aborted_by_reset || t.malformed) return;
    modes.sample(t,t.words.size());
  endfunction
endclass
