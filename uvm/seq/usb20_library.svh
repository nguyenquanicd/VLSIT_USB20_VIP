// SPDX-License-Identifier: Apache-2.0
class usb20_block_seq extends uvm_sequence #(usb20_item);
  `uvm_object_utils(usb20_block_seq)
  usb20_cfg cfg;
  usb20_item last_item;
  rand int unsigned count;
  rand bit [31:0] payload[];
  constraint shape { payload.size()==count; }
  bit prepared;

  rand bit [3:0] pid,endpoint;
  rand bit [6:0] address;
  rand bit [10:0] frame_number;
  constraint legal {
    pid inside {1,9,13,2,10,14,3,11,5};
    if(pid inside {3,11}) count inside {[0:1023]}; else count==0;
    (pid==13) -> endpoint==0;
  }

  function new(string name="usb20_block_seq");
    super.new(name);
  endfunction
  function void post_randomize();
    prepared=1;
  endfunction
  virtual function void configure_item(usb20_item q);
    q.opt_pid=pid; q.opt_addr=address; q.opt_ep=endpoint;
    q.opt_frame_number=frame_number;
  endfunction
  virtual task body();
    usb20_item q;
    if(!uvm_config_db #(usb20_cfg)::get(get_sequencer(),"","cfg",cfg))
      `uvm_fatal("USB20_SEQ","Missing sequencer configuration")
    if(!prepared) begin
      if(!this.randomize()) `uvm_fatal("USB20_SEQ","Inconsistent constraints")
    end
    prepared=0;
    q=usb20_item::type_id::create("block");
    start_item(q);
    q.extended_mode=1;
    foreach(payload[k]) q.words.push_back(payload[k] & 32'hff);
    configure_item(q);
    finish_item(q);
    last_item=q;
  endtask
endclass

class usb20_token_seq extends usb20_block_seq;
  `uvm_object_utils(usb20_token_seq)
  constraint variant { pid inside {1,9,13}; }
  function new(string name="usb20_token_seq");
    super.new(name);
  endfunction
endclass

class usb20_sof_seq extends usb20_block_seq;
  `uvm_object_utils(usb20_sof_seq)
  constraint variant { pid==5; }
  function new(string name="usb20_sof_seq");
    super.new(name);
  endfunction
endclass

class usb20_handshake_seq extends usb20_block_seq;
  `uvm_object_utils(usb20_handshake_seq)
  constraint variant { pid inside {2,10,14}; }
  function new(string name="usb20_handshake_seq");
    super.new(name);
  endfunction
endclass

class usb20_data_seq extends usb20_block_seq;
  `uvm_object_utils(usb20_data_seq)
  constraint variant { pid inside {3,11}; }
  function new(string name="usb20_data_seq");
    super.new(name);
  endfunction
endclass

class usb20_zlp_seq extends usb20_block_seq;
  `uvm_object_utils(usb20_zlp_seq)
  constraint variant { pid inside {3,11}; count==0; }
  function new(string name="usb20_zlp_seq");
    super.new(name);
  endfunction
endclass

class usb20_capture_seq extends uvm_sequence #(usb20_item);
  `uvm_object_utils(usb20_capture_seq)
  usb20_item last_item;
  function new(string name="usb20_capture_seq");
    super.new(name);
  endfunction
  virtual task body();
    last_item=usb20_item::type_id::create("capture");
    start_item(last_item);
    last_item.capture=1;
    finish_item(last_item);
  endtask
endclass

class usb20_error_seq extends uvm_sequence #(usb20_item);
  `uvm_object_utils(usb20_error_seq)
  usb20_item last_item;
  function new(string name="usb20_error_seq");
    super.new(name);
  endfunction
  virtual task body();
    last_item=usb20_item::type_id::create("fault");
    start_item(last_item);
    last_item.inj=usb20_item::UNKNOWN_DP;
    last_item.exp_chk_id=usb20_chk_pkg::CHECK_ID;
    finish_item(last_item);
  endtask
endclass
