// SPDX-License-Identifier: Apache-2.0
// Commands execute in the active driver under its reset and timeout policy.
virtual class usb20_service_item extends usb20_item;
  function new(string name="usb20_service_item");
    super.new(name);
    extended_mode=1;
  endfunction
  pure virtual task execute(virtual usb20_if bus);
endclass

class usb20_service_seq #(type CMD=usb20_item) extends uvm_sequence #(usb20_item);
  typedef usb20_service_seq #(CMD) self_t;
  `uvm_object_param_utils(self_t)
  CMD command;
  function new(string name="usb20_service_seq");
    super.new(name);
    command=CMD::type_id::create("command");
  endfunction
  virtual task body();
    if(command==null) `uvm_fatal("SERVICE","Missing command")
    start_item(command);
    finish_item(command);
  endtask
endclass

class usb20_hub_tt_control_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_hub_tt_control_cmd)
  usb20_service_types::tt_action_t p_action;
  usb20_service_types::tt_request_t p_request;
  usb20_service_types::tt_result_t p_result;
  logic [31:0] p_snapshot[$];

  function new(string name="usb20_hub_tt_control_cmd");
    super.new(name);
    p_action=usb20_service_types::TT_GET_STATE;
    p_request='0;
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_hub_tt_control_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_action=src.p_action; p_request=src.p_request;
    p_result=src.p_result; p_snapshot=src.p_snapshot;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_hub_tt_control_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_action!==other.p_action || p_request!==other.p_request ||
       p_result!==other.p_result || p_snapshot!==other.p_snapshot) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.hub_tt_control(p_action,p_request,p_result,p_snapshot,status);
  endtask
endclass
typedef usb20_service_seq #(usb20_hub_tt_control_cmd) usb20_hub_tt_control_seq;

class usb20_host_packet_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_host_packet_cmd)
  int unsigned p_pid; // input
  int unsigned p_addr; // input
  int unsigned p_ep; // input
  int unsigned p_frame_no; // input
  logic [31:0] p_data[$]; // input
  function new(string name="usb20_host_packet_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_host_packet_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_pid=src.p_pid;
    p_addr=src.p_addr;
    p_ep=src.p_ep;
    p_frame_no=src.p_frame_no;
    p_data=src.p_data;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_host_packet_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_pid!==other.p_pid) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_ep!==other.p_ep) return 0;
    if(p_frame_no!==other.p_frame_no) return 0;
    if(p_data!==other.p_data) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    if((!(p_pid inside {1,9,13,2,10,14,6,3,11,7,15,5}) && !(p_pid==4 && bus.high_speed)) ||
       p_addr>127 || p_ep>15 || p_frame_no>2047 ||
       p_data.size()>(bus.high_speed?1024:1023) ||
       (!(p_pid inside {3,11,7,15}) && p_data.size())) begin status=1; return; end
    bus.host_packet(p_pid,
      p_addr,
      p_ep,
      p_frame_no,
      p_data);
  endtask
endclass
typedef usb20_service_seq #(usb20_host_packet_cmd) usb20_host_packet_seq;

class usb20_host_transaction_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_host_transaction_cmd)
  int unsigned p_token; // input
  int unsigned p_addr; // input
  bit p_low_speed_via_hub; // input
  int unsigned p_ep; // input
  bit p_toggle; // input
  logic [31:0] p_data[$]; // inout
  int unsigned p_response_pid; // output
  function new(string name="usb20_host_transaction_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_host_transaction_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_token=src.p_token;
    p_addr=src.p_addr;
    p_low_speed_via_hub=src.p_low_speed_via_hub;
    p_ep=src.p_ep;
    p_toggle=src.p_toggle;
    p_data=src.p_data;
    p_response_pid=src.p_response_pid;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_host_transaction_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_token!==other.p_token) return 0;
    if(p_addr!==other.p_addr || p_low_speed_via_hub!==other.p_low_speed_via_hub) return 0;
    if(p_ep!==other.p_ep) return 0;
    if(p_toggle!==other.p_toggle) return 0;
    if(p_data!==other.p_data) return 0;
    if(p_response_pid!==other.p_response_pid) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    if((!(p_token inside {1,9,13}) && !(p_token==4 && bus.high_speed && !p_data.size())) || p_addr>127 || p_ep>15 ||
       (p_token==13 && (p_data.size()!=8 || p_toggle))) begin status=1; return; end
    bus.host_transaction(p_token,
      p_addr,
      p_ep,
      p_toggle,
      p_data,
      p_response_pid,p_low_speed_via_hub);
    if(!p_response_pid) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_host_transaction_cmd) usb20_host_transaction_seq;

class usb20_control_request_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_control_request_cmd)
  int unsigned p_addr; // input
  bit p_low_speed_via_hub; // input
  bit [63:0] p_setup_bytes; // input
  int unsigned p_max_packet; // input
  logic [31:0] p_data[$]; // inout
  bit p_ok; // output
  function new(string name="usb20_control_request_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_control_request_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_low_speed_via_hub=src.p_low_speed_via_hub;
    p_setup_bytes=src.p_setup_bytes;
    p_max_packet=src.p_max_packet;
    p_data=src.p_data;
    p_ok=src.p_ok;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_control_request_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr || p_low_speed_via_hub!==other.p_low_speed_via_hub) return 0;
    if(p_setup_bytes!==other.p_setup_bytes) return 0;
    if(p_max_packet!==other.p_max_packet) return 0;
    if(p_data!==other.p_data) return 0;
    if(p_ok!==other.p_ok) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    if(!p_max_packet) begin status=1; return; end
    bus.control_request(p_addr,
      p_setup_bytes,
      p_max_packet,
      p_data,
      p_ok,p_low_speed_via_hub);
    if(!p_ok) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_control_request_cmd) usb20_control_request_seq;

class usb20_read_string_descriptor_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_read_string_descriptor_cmd)
  logic [6:0] p_addr=0;
  logic [7:0] p_index=0;
  logic [15:0] p_langid=0;
  int unsigned p_max_packet=8;
  bit p_low_speed_via_hub=0;
  int unsigned p_in_nak_retries=0;
  logic [15:0] p_units[$];

  function new(string name="usb20_read_string_descriptor_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_read_string_descriptor_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_index=src.p_index;
    p_langid=src.p_langid;
    p_max_packet=src.p_max_packet;
    p_low_speed_via_hub=src.p_low_speed_via_hub;
    p_in_nak_retries=src.p_in_nak_retries;
    p_units=src.p_units;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_read_string_descriptor_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr || p_index!==other.p_index || p_langid!==other.p_langid ||
       p_max_packet!==other.p_max_packet || p_low_speed_via_hub!==other.p_low_speed_via_hub ||
       p_in_nak_retries!==other.p_in_nak_retries || p_units!==other.p_units) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.read_string_descriptor(p_addr,p_index,p_langid,p_max_packet,p_units,status,
                               p_low_speed_via_hub,p_in_nak_retries);
  endtask
endclass
typedef usb20_service_seq #(usb20_read_string_descriptor_cmd) usb20_read_string_descriptor_seq;

class usb20_detect_chirps_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_detect_chirps_cmd)
  int unsigned p_min_ticks; // input
  int unsigned p_max_ticks; // input
  int unsigned p_timeout_ticks; // input
  bit p_locked; // output
  function new(string name="usb20_detect_chirps_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_detect_chirps_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_min_ticks=src.p_min_ticks;
    p_max_ticks=src.p_max_ticks;
    p_timeout_ticks=src.p_timeout_ticks;
    p_locked=src.p_locked;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_detect_chirps_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_min_ticks!==other.p_min_ticks) return 0;
    if(p_max_ticks!==other.p_max_ticks) return 0;
    if(p_timeout_ticks!==other.p_timeout_ticks) return 0;
    if(p_locked!==other.p_locked) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.detect_chirps(p_min_ticks,
      p_max_ticks,
      p_timeout_ticks,
      p_locked);
    if(!p_locked) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_detect_chirps_cmd) usb20_detect_chirps_seq;

class usb20_enumerate_device_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_enumerate_device_cmd)
  bit [6:0] p_new_addr; // input
  int unsigned p_recovery_ticks; // input
  logic [31:0] p_device_desc[$]; // output
  logic [31:0] p_config_desc[$]; // output
  bit p_success; // output
  function new(string name="usb20_enumerate_device_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_enumerate_device_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_new_addr=src.p_new_addr;
    p_recovery_ticks=src.p_recovery_ticks;
    p_device_desc=src.p_device_desc;
    p_config_desc=src.p_config_desc;
    p_success=src.p_success;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_enumerate_device_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_new_addr!==other.p_new_addr) return 0;
    if(p_recovery_ticks!==other.p_recovery_ticks) return 0;
    if(p_device_desc!==other.p_device_desc) return 0;
    if(p_config_desc!==other.p_config_desc) return 0;
    if(p_success!==other.p_success) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.enumerate_device(p_new_addr,
      p_recovery_ticks,
      p_device_desc,
      p_config_desc,
      p_success);
    if(!p_success) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_enumerate_device_cmd) usb20_enumerate_device_seq;

class usb20_run_periodic_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_run_periodic_cmd)
  usb20_service_types::periodic_ep p_schedule[$]; // inout
  int unsigned p_frames; // input
  int unsigned p_ticks_per_slot; // input
  function new(string name="usb20_run_periodic_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_run_periodic_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_schedule=src.p_schedule;
    p_frames=src.p_frames;
    p_ticks_per_slot=src.p_ticks_per_slot;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_run_periodic_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_schedule!==other.p_schedule) return 0;
    if(p_frames!==other.p_frames) return 0;
    if(p_ticks_per_slot!==other.p_ticks_per_slot) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    if(!p_ticks_per_slot) begin status=1; return; end
    bus.run_periodic(p_schedule,
      p_frames,
      p_ticks_per_slot);
  endtask
endclass
typedef usb20_service_seq #(usb20_run_periodic_cmd) usb20_run_periodic_seq;

class usb20_host_negotiate_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_host_negotiate_cmd)
  int unsigned p_min_k; // input
  int unsigned p_timeout_ticks; // input
  int unsigned p_chirp_ticks; // input
  int unsigned p_pairs; // input
  bit p_success; // output
  function new(string name="usb20_host_negotiate_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_host_negotiate_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_min_k=src.p_min_k;
    p_timeout_ticks=src.p_timeout_ticks;
    p_chirp_ticks=src.p_chirp_ticks;
    p_pairs=src.p_pairs;
    p_success=src.p_success;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_host_negotiate_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_min_k!==other.p_min_k) return 0;
    if(p_timeout_ticks!==other.p_timeout_ticks) return 0;
    if(p_chirp_ticks!==other.p_chirp_ticks) return 0;
    if(p_pairs!==other.p_pairs) return 0;
    if(p_success!==other.p_success) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.host_negotiate(p_min_k,
      p_timeout_ticks,
      p_chirp_ticks,
      p_pairs,
      p_success);
    if(!p_success) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_host_negotiate_cmd) usb20_host_negotiate_seq;

class usb20_split_phase_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_split_phase_cmd)
  bit[6:0] p_hub; // input
  bit[6:0] p_port_no; // input
  bit[6:0] p_addr; // input
  bit[3:0] p_ep; // input
  bit[3:0] p_token; // input
  bit p_complete; // input
  bit p_bulk; // input
  bit p_slow; // input
  bit p_toggle; // input
  logic[31:0] p_payload[$]; // inout
  int unsigned p_pid; // output
  function new(string name="usb20_split_phase_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_split_phase_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_hub=src.p_hub;
    p_port_no=src.p_port_no;
    p_addr=src.p_addr;
    p_ep=src.p_ep;
    p_token=src.p_token;
    p_complete=src.p_complete;
    p_bulk=src.p_bulk;
    p_slow=src.p_slow;
    p_toggle=src.p_toggle;
    p_payload=src.p_payload;
    p_pid=src.p_pid;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_split_phase_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_hub!==other.p_hub) return 0;
    if(p_port_no!==other.p_port_no) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_ep!==other.p_ep) return 0;
    if(p_token!==other.p_token) return 0;
    if(p_complete!==other.p_complete) return 0;
    if(p_bulk!==other.p_bulk) return 0;
    if(p_slow!==other.p_slow) return 0;
    if(p_toggle!==other.p_toggle) return 0;
    if(p_payload!==other.p_payload) return 0;
    if(p_pid!==other.p_pid) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.split_phase(p_hub,
      p_port_no,
      p_addr,
      p_ep,
      p_token,
      p_complete,
      p_bulk,
      p_slow,
      p_toggle,
      p_payload,
      p_pid);
    if(!p_pid) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_split_phase_cmd) usb20_split_phase_seq;

class usb20_class_request_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_class_request_cmd)
  int unsigned p_addr; // input
  int unsigned p_mps; // input
  bit[15:0] p_iface; // input
  bit[15:0] p_value; // input
  bit[15:0] p_length; // input
  byte unsigned p_request; // input
  bit p_rd; // input
  logic[31:0] p_data[$]; // inout
  bit p_ok; // output
  function new(string name="usb20_class_request_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_class_request_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_mps=src.p_mps;
    p_iface=src.p_iface;
    p_value=src.p_value;
    p_length=src.p_length;
    p_request=src.p_request;
    p_rd=src.p_rd;
    p_data=src.p_data;
    p_ok=src.p_ok;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_class_request_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_mps!==other.p_mps) return 0;
    if(p_iface!==other.p_iface) return 0;
    if(p_value!==other.p_value) return 0;
    if(p_length!==other.p_length) return 0;
    if(p_request!==other.p_request) return 0;
    if(p_rd!==other.p_rd) return 0;
    if(p_data!==other.p_data) return 0;
    if(p_ok!==other.p_ok) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    if(!p_mps) begin status=1; return; end
    bus.class_request(p_addr,
      p_mps,
      p_iface,
      p_value,
      p_length,
      p_request,
      p_rd,
      p_data,
      p_ok);
    if(!p_ok) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_class_request_cmd) usb20_class_request_seq;

class usb20_hid_get_report_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_hid_get_report_cmd)
  int unsigned p_addr; // input
  int unsigned p_mps; // input
  bit[15:0] p_iface; // input
  bit[15:0] p_length; // input
  byte unsigned p_kind; // input
  byte unsigned p_id; // input
  logic[31:0] p_data[$]; // output
  bit p_ok; // output
  function new(string name="usb20_hid_get_report_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_hid_get_report_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_mps=src.p_mps;
    p_iface=src.p_iface;
    p_length=src.p_length;
    p_kind=src.p_kind;
    p_id=src.p_id;
    p_data=src.p_data;
    p_ok=src.p_ok;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_hid_get_report_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_mps!==other.p_mps) return 0;
    if(p_iface!==other.p_iface) return 0;
    if(p_length!==other.p_length) return 0;
    if(p_kind!==other.p_kind) return 0;
    if(p_id!==other.p_id) return 0;
    if(p_data!==other.p_data) return 0;
    if(p_ok!==other.p_ok) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    if(!p_mps) begin status=1; return; end
    bus.hid_get_report(p_addr,
      p_mps,
      p_iface,
      p_length,
      p_kind,
      p_id,
      p_data,
      p_ok);
    if(!p_ok) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_hid_get_report_cmd) usb20_hid_get_report_seq;

class usb20_cdc_line_coding_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_cdc_line_coding_cmd)
  int unsigned p_addr; // input
  int unsigned p_mps; // input
  bit[15:0] p_iface; // input
  int unsigned p_baud; // input
  byte unsigned p_stops; // input
  byte unsigned p_parity; // input
  byte unsigned p_width; // input
  bit p_ok; // output
  function new(string name="usb20_cdc_line_coding_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_cdc_line_coding_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_mps=src.p_mps;
    p_iface=src.p_iface;
    p_baud=src.p_baud;
    p_stops=src.p_stops;
    p_parity=src.p_parity;
    p_width=src.p_width;
    p_ok=src.p_ok;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_cdc_line_coding_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_mps!==other.p_mps) return 0;
    if(p_iface!==other.p_iface) return 0;
    if(p_baud!==other.p_baud) return 0;
    if(p_stops!==other.p_stops) return 0;
    if(p_parity!==other.p_parity) return 0;
    if(p_width!==other.p_width) return 0;
    if(p_ok!==other.p_ok) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    if(!p_mps) begin status=1; return; end
    bus.cdc_line_coding(p_addr,
      p_mps,
      p_iface,
      p_baud,
      p_stops,
      p_parity,
      p_width,
      p_ok);
    if(!p_ok) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_cdc_line_coding_cmd) usb20_cdc_line_coding_seq;

class usb20_periodic_split_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_periodic_split_cmd)
  bit[6:0] p_hub; // input
  bit[6:0] p_port_no; // input
  bit[6:0] p_addr; // input
  bit[3:0] p_ep; // input
  bit p_iso; // input
  bit p_rd; // input
  bit p_slow; // input
  bit p_toggle; // input
  int unsigned p_slot_ticks; // input
  int unsigned p_complete_slots; // input
  logic[31:0] p_payload[$]; // inout
  int unsigned p_result; // output
  function new(string name="usb20_periodic_split_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_periodic_split_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_hub=src.p_hub;
    p_port_no=src.p_port_no;
    p_addr=src.p_addr;
    p_ep=src.p_ep;
    p_iso=src.p_iso;
    p_rd=src.p_rd;
    p_slow=src.p_slow;
    p_toggle=src.p_toggle;
    p_slot_ticks=src.p_slot_ticks;
    p_complete_slots=src.p_complete_slots;
    p_payload=src.p_payload;
    p_result=src.p_result;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_periodic_split_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_hub!==other.p_hub) return 0;
    if(p_port_no!==other.p_port_no) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_ep!==other.p_ep) return 0;
    if(p_iso!==other.p_iso) return 0;
    if(p_rd!==other.p_rd) return 0;
    if(p_slow!==other.p_slow) return 0;
    if(p_toggle!==other.p_toggle) return 0;
    if(p_slot_ticks!==other.p_slot_ticks) return 0;
    if(p_complete_slots!==other.p_complete_slots) return 0;
    if(p_payload!==other.p_payload) return 0;
    if(p_result!==other.p_result) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.periodic_split(p_hub,
      p_port_no,
      p_addr,
      p_ep,
      p_iso,
      p_rd,
      p_slow,
      p_toggle,
      p_slot_ticks,
      p_complete_slots,
      p_payload,
      p_result);
  endtask
endclass
typedef usb20_service_seq #(usb20_periodic_split_cmd) usb20_periodic_split_seq;

class usb20_split_calendar_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_split_calendar_cmd)
  usb20_service_types::reservation_t p_entries[$]; // inout
  int unsigned p_frames; // input
  int unsigned p_first_frame; // input
  int unsigned p_slot_ticks; // input
  int p_status; // output
  function new(string name="usb20_split_calendar_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_split_calendar_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_entries=src.p_entries;
    p_frames=src.p_frames;
    p_first_frame=src.p_first_frame;
    p_slot_ticks=src.p_slot_ticks;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_split_calendar_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_entries!==other.p_entries) return 0;
    if(p_frames!==other.p_frames) return 0;
    if(p_first_frame!==other.p_first_frame) return 0;
    if(p_slot_ticks!==other.p_slot_ticks) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    if(!p_slot_ticks) begin status=1; return; end
    bus.split_calendar(p_entries,
      p_frames,
      p_first_frame,
      p_slot_ticks,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_split_calendar_cmd) usb20_split_calendar_seq;

// Keep a dependent series on one sequencer. Results are independent copies.
class usb20_chain_seq extends uvm_sequence #(usb20_item);
  `uvm_object_utils(usb20_chain_seq)
  usb20_item requests[$],results[$];
  bit stop_on_error=1;
  int first_error;
  function new(string name="usb20_chain_seq");
    super.new(name);
  endfunction
  virtual function void prepare_step(int unsigned index_in_chain,usb20_item q);
  endfunction
  virtual task body();
    usb20_item q;
    first_error=-1;
    results.delete();
    foreach(requests[i]) if(requests[i]==null) `uvm_fatal("CHAIN","Null request")
    if(!requests.size()) return;
    lock();
    foreach(requests[i]) begin
      if(!$cast(q,requests[i].clone()) || q==null)
        `uvm_fatal("CHAIN","Clone failed")
      prepare_step(i,q);
      start_item(q);
      finish_item(q);
      results.push_back(q);
      if(q.completion!=usb20_item::OK) begin
        if(first_error<0) first_error=i;
        if(stop_on_error || q.aborted) break;
      end
    end
    unlock();
  endtask
endclass

class usb20_ping_seq extends usb20_host_transaction_seq;
  `uvm_object_utils(usb20_ping_seq)
  int unsigned retry_limit=0;
  int unsigned history[$];
  function new(string name="usb20_ping_seq");
    super.new(name);
  endfunction
  virtual task body();
    history.delete();
    command.p_token=4; command.p_data.delete();
    forever begin
      command.p_response_pid=0;
      super.body();
      history.push_back(command.p_response_pid);
      if(command.completion!=usb20_item::OK || command.p_response_pid!=10 ||
         history.size()>retry_limit) return;
    end
  endtask
endclass

class usb20_bulk_transfer_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_bulk_transfer_cmd)
  bit p_rd; // input
  bit [6:0] p_addr; // input
  bit [3:0] p_ep; // input
  int unsigned p_mps; // input
  int unsigned p_requested; // input
  bit p_append_zlp; // input
  int unsigned p_retries; // input
  int unsigned p_backoff_ticks; // input
  logic [31:0] p_data[$]; // inout
  int unsigned p_completed; // output
  int unsigned p_packets; // output
  int unsigned p_status; // output
  bit p_next_toggle; // output
  logic [31:0] p_history[$]; // output
  function new(string name="usb20_bulk_transfer_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_bulk_transfer_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_rd=src.p_rd;
    p_addr=src.p_addr;
    p_ep=src.p_ep;
    p_mps=src.p_mps;
    p_requested=src.p_requested;
    p_append_zlp=src.p_append_zlp;
    p_retries=src.p_retries;
    p_backoff_ticks=src.p_backoff_ticks;
    p_data=src.p_data;
    p_completed=src.p_completed;
    p_packets=src.p_packets;
    p_status=src.p_status;
    p_next_toggle=src.p_next_toggle;
    p_history=src.p_history;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_bulk_transfer_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_rd!==other.p_rd) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_ep!==other.p_ep) return 0;
    if(p_mps!==other.p_mps) return 0;
    if(p_requested!==other.p_requested) return 0;
    if(p_append_zlp!==other.p_append_zlp) return 0;
    if(p_retries!==other.p_retries) return 0;
    if(p_backoff_ticks!==other.p_backoff_ticks) return 0;
    if(p_data!==other.p_data) return 0;
    if(p_completed!==other.p_completed) return 0;
    if(p_packets!==other.p_packets) return 0;
    if(p_status!==other.p_status) return 0;
    if(p_next_toggle!==other.p_next_toggle) return 0;
    if(p_history!==other.p_history) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    p_history.delete(); p_completed=0; p_packets=0; p_status=4;
    bus.bulk_transfer(p_rd,
      p_addr,
      p_ep,
      p_mps,
      p_requested,
      p_append_zlp,
      p_retries,
      p_backoff_ticks,
      p_data,
      p_completed,
      p_packets,
      p_status,
      p_next_toggle,
      p_history);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_bulk_transfer_cmd) usb20_bulk_transfer_seq;

class usb20_endpoint_halt_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_endpoint_halt_cmd)
  bit [6:0] p_addr; // input
  bit [3:0] p_ep; // input
  bit p_rd; // input
  bit p_set_halt; // input
  bit p_ok; // output
  function new(string name="usb20_endpoint_halt_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_endpoint_halt_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_ep=src.p_ep;
    p_rd=src.p_rd;
    p_set_halt=src.p_set_halt;
    p_ok=src.p_ok;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_endpoint_halt_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_ep!==other.p_ep) return 0;
    if(p_rd!==other.p_rd) return 0;
    if(p_set_halt!==other.p_set_halt) return 0;
    if(p_ok!==other.p_ok) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.endpoint_halt(p_addr,
      p_ep,
      p_rd,
      p_set_halt,
      p_ok);
    if(!p_ok) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_endpoint_halt_cmd) usb20_endpoint_halt_seq;

class usb20_endpoint_status_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_endpoint_status_cmd)
  bit [6:0] p_addr; // input
  bit [3:0] p_ep; // input
  bit p_rd; // input
  bit p_halted; // output
  bit p_ok; // output
  function new(string name="usb20_endpoint_status_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_endpoint_status_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_ep=src.p_ep;
    p_rd=src.p_rd;
    p_halted=src.p_halted;
    p_ok=src.p_ok;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_endpoint_status_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_ep!==other.p_ep) return 0;
    if(p_rd!==other.p_rd) return 0;
    if(p_halted!==other.p_halted) return 0;
    if(p_ok!==other.p_ok) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.endpoint_status(p_addr,
      p_ep,
      p_rd,
      p_halted,
      p_ok);
    if(!p_ok) status=2;
  endtask
endclass
typedef usb20_service_seq #(usb20_endpoint_status_cmd) usb20_endpoint_status_seq;

class usb20_select_interface_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_select_interface_cmd)
  bit [6:0] p_addr; // input
  byte unsigned p_number; // input
  byte unsigned p_setting; // input
  int unsigned p_mps; // input
  int unsigned p_status; // output
  function new(string name="usb20_select_interface_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_select_interface_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_number=src.p_number;
    p_setting=src.p_setting;
    p_mps=src.p_mps;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_select_interface_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_number!==other.p_number) return 0;
    if(p_setting!==other.p_setting) return 0;
    if(p_mps!==other.p_mps) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.select_interface(p_addr,
      p_number,
      p_setting,
      p_mps,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_select_interface_cmd) usb20_select_interface_seq;

class usb20_get_interface_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_get_interface_cmd)
  bit [6:0] p_addr; // input
  byte unsigned p_number; // input
  int unsigned p_mps; // input
  byte unsigned p_setting; // output
  int unsigned p_status; // output
  function new(string name="usb20_get_interface_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_get_interface_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_number=src.p_number;
    p_mps=src.p_mps;
    p_setting=src.p_setting;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_get_interface_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_number!==other.p_number) return 0;
    if(p_mps!==other.p_mps) return 0;
    if(p_setting!==other.p_setting) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.get_interface(p_addr,
      p_number,
      p_mps,
      p_setting,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_get_interface_cmd) usb20_get_interface_seq;


class usb20_lpm_request_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_lpm_request_cmd)
  logic [6:0] p_addr=0;
  logic [3:0] p_ep=0;
  usb20_chk_pkg::lpm_attributes_t p_attributes=11'h001;
  int unsigned p_response_ticks=0,p_max_attempts=3;
  bit p_besl_mode;
  bit [3:0] p_response_pid;
  int unsigned p_status;

  function new(string name="usb20_lpm_request_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_lpm_request_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_ep=src.p_ep;
    p_attributes=src.p_attributes;
    p_response_ticks=src.p_response_ticks;
    p_max_attempts=src.p_max_attempts; p_besl_mode=src.p_besl_mode;
    p_response_pid=src.p_response_pid;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_lpm_request_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_addr===other.p_addr && p_ep===other.p_ep &&
           p_attributes===other.p_attributes && p_response_ticks==other.p_response_ticks &&
           p_max_attempts==other.p_max_attempts && p_besl_mode==other.p_besl_mode &&
           p_response_pid==other.p_response_pid && p_status==other.p_status &&
           super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.host_lpm_request(p_addr,p_ep,p_attributes,p_response_pid,p_status,
                         p_response_ticks,p_max_attempts,p_besl_mode);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_lpm_request_cmd) usb20_lpm_request_seq;

class usb20_hub_lpm_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_hub_lpm_cmd)
  usb20_chk_pkg::hub_lpm_action_t p_action=usb20_chk_pkg::HUB_LPM_ENTER;
  bit [6:0] p_hub_addr,p_device_addr;
  bit [3:0] p_port,p_hird;
  bit p_remote_wake;
  int unsigned p_mps=64,p_nak_retries=32;
  byte unsigned p_completion_code;
  int unsigned p_status;

  function new(string name="usb20_hub_lpm_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_hub_lpm_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_action=src.p_action; p_hub_addr=src.p_hub_addr; p_device_addr=src.p_device_addr;
    p_port=src.p_port; p_hird=src.p_hird; p_remote_wake=src.p_remote_wake;
    p_mps=src.p_mps; p_nak_retries=src.p_nak_retries;
    p_completion_code=src.p_completion_code; p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_hub_lpm_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_action==other.p_action && p_hub_addr==other.p_hub_addr &&
           p_device_addr==other.p_device_addr && p_port==other.p_port &&
           p_hird==other.p_hird && p_remote_wake==other.p_remote_wake &&
           p_mps==other.p_mps && p_nak_retries==other.p_nak_retries &&
           p_completion_code==other.p_completion_code && p_status==other.p_status &&
           super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.hub_lpm_port(p_action,p_hub_addr,p_port,p_device_addr,p_hird,p_remote_wake,
                     p_mps,p_nak_retries,p_completion_code,p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_hub_lpm_cmd) usb20_hub_lpm_seq;

class usb20_lpm_resume_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_lpm_resume_cmd)
  time p_wait_time=0,p_reflect_time=60us;
  int unsigned p_status;

  function new(string name="usb20_lpm_resume_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_lpm_resume_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_wait_time=src.p_wait_time;
    p_reflect_time=src.p_reflect_time;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_lpm_resume_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_wait_time===other.p_wait_time && p_reflect_time===other.p_reflect_time &&
           p_status==other.p_status && super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.host_lpm_resume(p_wait_time,p_reflect_time,p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_lpm_resume_cmd) usb20_lpm_resume_seq;

class usb20_get_synch_frame_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_get_synch_frame_cmd)
  bit [6:0] p_addr; // input
  byte unsigned p_endpoint_address; // input
  int unsigned p_mps; // input
  bit [10:0] p_frame; // output
  int unsigned p_status; // output
  function new(string name="usb20_get_synch_frame_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_get_synch_frame_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_endpoint_address=src.p_endpoint_address;
    p_mps=src.p_mps;
    p_frame=src.p_frame;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_get_synch_frame_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_endpoint_address!==other.p_endpoint_address) return 0;
    if(p_mps!==other.p_mps) return 0;
    if(p_frame!==other.p_frame) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.get_synch_frame(p_addr,
      p_endpoint_address,
      p_mps,
      p_frame,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_get_synch_frame_cmd) usb20_get_synch_frame_seq;


class usb20_enumerate_configurations_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_enumerate_configurations_cmd)
  bit [6:0] p_new_addr; // input
  int unsigned p_recovery_ticks; // input
  byte unsigned p_select_value; // input
  bit p_select_first; // input
  logic [31:0] p_device_desc[$]; // output
  logic [31:0] p_descriptors[$]; // output
  int unsigned p_lengths[$]; // output
  byte unsigned p_values[$]; // output
  int unsigned p_status; // output
  function new(string name="usb20_enumerate_configurations_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_enumerate_configurations_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_new_addr=src.p_new_addr;
    p_recovery_ticks=src.p_recovery_ticks;
    p_select_value=src.p_select_value;
    p_select_first=src.p_select_first;
    p_device_desc=src.p_device_desc;
    p_descriptors=src.p_descriptors;
    p_lengths=src.p_lengths;
    p_values=src.p_values;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_enumerate_configurations_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_new_addr!==other.p_new_addr) return 0;
    if(p_recovery_ticks!==other.p_recovery_ticks) return 0;
    if(p_select_value!==other.p_select_value) return 0;
    if(p_select_first!==other.p_select_first) return 0;
    if(p_device_desc!==other.p_device_desc) return 0;
    if(p_descriptors!==other.p_descriptors) return 0;
    if(p_lengths!==other.p_lengths) return 0;
    if(p_values!==other.p_values) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.enumerate_configurations(p_new_addr,
      p_recovery_ticks,
      p_select_value,
      p_select_first,
      p_device_desc,
      p_descriptors,
      p_lengths,
      p_values,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_enumerate_configurations_cmd) usb20_enumerate_configurations_seq;


class usb20_discover_lpm_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_discover_lpm_cmd)
  bit [6:0] p_addr;
  int unsigned p_mps;
  usb20_chk_pkg::lpm_capability_t p_capability;
  logic [31:0] p_bos[$];
  int unsigned p_status;

  function new(string name="usb20_discover_lpm_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_discover_lpm_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_mps=src.p_mps;
    p_capability=src.p_capability;
    p_bos=src.p_bos;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_discover_lpm_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_addr==other.p_addr && p_mps==other.p_mps &&
           p_capability===other.p_capability && p_bos===other.p_bos &&
           p_status==other.p_status && super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.discover_lpm_capability(p_addr,p_mps,p_capability,p_bos,p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_discover_lpm_cmd) usb20_discover_lpm_seq;

class usb20_discover_other_speed_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_discover_other_speed_cmd)
  bit [6:0] p_addr;
  int unsigned p_mps;
  logic [31:0] p_qualifier[$],p_descriptors[$];
  int unsigned p_lengths[$];
  byte unsigned p_values[$];
  int unsigned p_status;

  function new(string name="usb20_discover_other_speed_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_discover_other_speed_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_mps=src.p_mps;
    p_qualifier=src.p_qualifier;
    p_descriptors=src.p_descriptors;
    p_lengths=src.p_lengths;
    p_values=src.p_values;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_discover_other_speed_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_addr===other.p_addr && p_mps===other.p_mps &&
           p_qualifier===other.p_qualifier && p_descriptors===other.p_descriptors &&
           p_lengths===other.p_lengths && p_values===other.p_values &&
           p_status===other.p_status && super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.discover_other_speed(p_addr,p_mps,p_qualifier,p_descriptors,p_lengths,p_values,p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_discover_other_speed_cmd) usb20_discover_other_speed_seq;


class usb20_select_configuration_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_select_configuration_cmd)
  bit [6:0] p_addr; // input
  byte unsigned p_value; // input
  int unsigned p_mps; // input
  int unsigned p_status; // output
  function new(string name="usb20_select_configuration_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_select_configuration_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addr=src.p_addr;
    p_value=src.p_value;
    p_mps=src.p_mps;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_select_configuration_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addr!==other.p_addr) return 0;
    if(p_value!==other.p_value) return 0;
    if(p_mps!==other.p_mps) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.select_configuration(p_addr,
      p_value,
      p_mps,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_select_configuration_cmd) usb20_select_configuration_seq;


class usb20_plan_splits_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_plan_splits_cmd)
  usb20_service_types::reservation_t p_entries[$]; // inout
  bit p_movable[$]; // input
  int unsigned p_frames; // input
  int unsigned p_first_frame; // input
  int unsigned p_search_limit; // input
  int p_slot_owner[$]; // output
  int p_slot_step[$]; // output
  longint unsigned p_visited; // output
  int p_status; // output
  function new(string name="usb20_plan_splits_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_plan_splits_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_entries=src.p_entries;
    p_movable=src.p_movable;
    p_frames=src.p_frames;
    p_first_frame=src.p_first_frame;
    p_search_limit=src.p_search_limit;
    p_slot_owner=src.p_slot_owner;
    p_slot_step=src.p_slot_step;
    p_visited=src.p_visited;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_plan_splits_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_entries!==other.p_entries) return 0;
    if(p_movable!==other.p_movable) return 0;
    if(p_frames!==other.p_frames) return 0;
    if(p_first_frame!==other.p_first_frame) return 0;
    if(p_search_limit!==other.p_search_limit) return 0;
    if(p_slot_owner!==other.p_slot_owner) return 0;
    if(p_slot_step!==other.p_slot_step) return 0;
    if(p_visited!==other.p_visited) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.plan_splits(p_entries,
      p_movable,
      p_frames,
      p_first_frame,
      p_search_limit,
      p_slot_owner,
      p_slot_step,
      p_visited,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_plan_splits_cmd) usb20_plan_splits_seq;


class usb20_bulk_round_robin_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_bulk_round_robin_cmd)
  bit [6:0] p_addresses[$]; // input
  bit [3:0] p_endpoints[$]; // input
  bit p_reads[$]; // input
  int unsigned p_sizes[$]; // input
  int unsigned p_lengths[$]; // input
  bit p_zlps[$]; // input
  int unsigned p_retries; // input
  int unsigned p_backoff_ticks; // input
  logic [31:0] p_bytes[$]; // inout
  int unsigned p_completed[$]; // output
  int unsigned p_packets[$]; // output
  int unsigned p_codes[$]; // output
  bit p_toggles[$]; // output
  int unsigned p_owners[$]; // output
  logic [31:0] p_history[$]; // output
  int unsigned p_status; // output
  function new(string name="usb20_bulk_round_robin_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_bulk_round_robin_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addresses=src.p_addresses;
    p_endpoints=src.p_endpoints;
    p_reads=src.p_reads;
    p_sizes=src.p_sizes;
    p_lengths=src.p_lengths;
    p_zlps=src.p_zlps;
    p_retries=src.p_retries;
    p_backoff_ticks=src.p_backoff_ticks;
    p_bytes=src.p_bytes;
    p_completed=src.p_completed;
    p_packets=src.p_packets;
    p_codes=src.p_codes;
    p_toggles=src.p_toggles;
    p_owners=src.p_owners;
    p_history=src.p_history;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_bulk_round_robin_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addresses!==other.p_addresses) return 0;
    if(p_endpoints!==other.p_endpoints) return 0;
    if(p_reads!==other.p_reads) return 0;
    if(p_sizes!==other.p_sizes) return 0;
    if(p_lengths!==other.p_lengths) return 0;
    if(p_zlps!==other.p_zlps) return 0;
    if(p_retries!==other.p_retries) return 0;
    if(p_backoff_ticks!==other.p_backoff_ticks) return 0;
    if(p_bytes!==other.p_bytes) return 0;
    if(p_completed!==other.p_completed) return 0;
    if(p_packets!==other.p_packets) return 0;
    if(p_codes!==other.p_codes) return 0;
    if(p_toggles!==other.p_toggles) return 0;
    if(p_owners!==other.p_owners) return 0;
    if(p_history!==other.p_history) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.bulk_round_robin(p_addresses,
      p_endpoints,
      p_reads,
      p_sizes,
      p_lengths,
      p_zlps,
      p_retries,
      p_backoff_ticks,
      p_bytes,
      p_completed,
      p_packets,
      p_codes,
      p_toggles,
      p_owners,
      p_history,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_bulk_round_robin_cmd) usb20_bulk_round_robin_seq;

class usb20_mixed_calendar_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_mixed_calendar_cmd)
  usb20_service_types::periodic_ep p_schedule[$]; // inout
  int unsigned p_frames; // input
  int unsigned p_ticks_per_slot; // input
  int unsigned p_slots_used[$]; // output
  bit [6:0] p_addresses[$]; // input
  bit [3:0] p_endpoints[$]; // input
  bit p_reads[$]; // input
  int unsigned p_sizes[$]; // input
  int unsigned p_lengths[$]; // input
  bit p_zlps[$]; // input
  int unsigned p_retries; // input
  logic [31:0] p_bytes[$]; // inout
  int unsigned p_completed[$]; // output
  int unsigned p_packets[$]; // output
  int unsigned p_codes[$]; // output
  bit p_toggles[$]; // output
  int unsigned p_owners[$]; // output
  logic [31:0] p_history[$]; // output
  int unsigned p_status; // output
  function new(string name="usb20_mixed_calendar_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_mixed_calendar_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_schedule=src.p_schedule;
    p_frames=src.p_frames;
    p_ticks_per_slot=src.p_ticks_per_slot;
    p_slots_used=src.p_slots_used;
    p_addresses=src.p_addresses;
    p_endpoints=src.p_endpoints;
    p_reads=src.p_reads;
    p_sizes=src.p_sizes;
    p_lengths=src.p_lengths;
    p_zlps=src.p_zlps;
    p_retries=src.p_retries;
    p_bytes=src.p_bytes;
    p_completed=src.p_completed;
    p_packets=src.p_packets;
    p_codes=src.p_codes;
    p_toggles=src.p_toggles;
    p_owners=src.p_owners;
    p_history=src.p_history;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_mixed_calendar_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_schedule!==other.p_schedule) return 0;
    if(p_frames!==other.p_frames) return 0;
    if(p_ticks_per_slot!==other.p_ticks_per_slot) return 0;
    if(p_slots_used!==other.p_slots_used) return 0;
    if(p_addresses!==other.p_addresses) return 0;
    if(p_endpoints!==other.p_endpoints) return 0;
    if(p_reads!==other.p_reads) return 0;
    if(p_sizes!==other.p_sizes) return 0;
    if(p_lengths!==other.p_lengths) return 0;
    if(p_zlps!==other.p_zlps) return 0;
    if(p_retries!==other.p_retries) return 0;
    if(p_bytes!==other.p_bytes) return 0;
    if(p_completed!==other.p_completed) return 0;
    if(p_packets!==other.p_packets) return 0;
    if(p_codes!==other.p_codes) return 0;
    if(p_toggles!==other.p_toggles) return 0;
    if(p_owners!==other.p_owners) return 0;
    if(p_history!==other.p_history) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.mixed_calendar(p_schedule,
      p_frames,
      p_ticks_per_slot,
      p_slots_used,
      p_addresses,
      p_endpoints,
      p_reads,
      p_sizes,
      p_lengths,
      p_zlps,
      p_retries,
      p_bytes,
      p_completed,
      p_packets,
      p_codes,
      p_toggles,
      p_owners,
      p_history,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_mixed_calendar_cmd) usb20_mixed_calendar_seq;

class usb20_hub_calendar_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_hub_calendar_cmd)
  usb20_service_types::reservation_t p_entries[$]; // inout
  bit p_share_slots; // input
  int unsigned p_first_frame; // input
  int unsigned p_overrun_slot; // output
  usb20_service_types::periodic_ep p_schedule[$]; // inout
  int unsigned p_frames; // input
  int unsigned p_ticks_per_slot; // input
  int unsigned p_slots_used[$]; // output
  bit [6:0] p_addresses[$]; // input
  bit [3:0] p_endpoints[$]; // input
  bit p_reads[$]; // input
  int unsigned p_sizes[$]; // input
  int unsigned p_lengths[$]; // input
  bit p_zlps[$]; // input
  int unsigned p_retries; // input
  logic [31:0] p_bytes[$]; // inout
  int unsigned p_completed[$]; // output
  int unsigned p_packets[$]; // output
  int unsigned p_codes[$]; // output
  bit p_toggles[$]; // output
  int unsigned p_owners[$]; // output
  logic [31:0] p_history[$]; // output
  int unsigned p_status; // output
  function new(string name="usb20_hub_calendar_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_hub_calendar_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_entries=src.p_entries;
    p_share_slots=src.p_share_slots;
    p_first_frame=src.p_first_frame;
    p_overrun_slot=src.p_overrun_slot;
    p_schedule=src.p_schedule;
    p_frames=src.p_frames;
    p_ticks_per_slot=src.p_ticks_per_slot;
    p_slots_used=src.p_slots_used;
    p_addresses=src.p_addresses;
    p_endpoints=src.p_endpoints;
    p_reads=src.p_reads;
    p_sizes=src.p_sizes;
    p_lengths=src.p_lengths;
    p_zlps=src.p_zlps;
    p_retries=src.p_retries;
    p_bytes=src.p_bytes;
    p_completed=src.p_completed;
    p_packets=src.p_packets;
    p_codes=src.p_codes;
    p_toggles=src.p_toggles;
    p_owners=src.p_owners;
    p_history=src.p_history;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_hub_calendar_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_entries!==other.p_entries) return 0;
    if(p_share_slots!==other.p_share_slots) return 0;
    if(p_first_frame!==other.p_first_frame) return 0;
    if(p_overrun_slot!==other.p_overrun_slot) return 0;
    if(p_schedule!==other.p_schedule) return 0;
    if(p_frames!==other.p_frames) return 0;
    if(p_ticks_per_slot!==other.p_ticks_per_slot) return 0;
    if(p_slots_used!==other.p_slots_used) return 0;
    if(p_addresses!==other.p_addresses) return 0;
    if(p_endpoints!==other.p_endpoints) return 0;
    if(p_reads!==other.p_reads) return 0;
    if(p_sizes!==other.p_sizes) return 0;
    if(p_lengths!==other.p_lengths) return 0;
    if(p_zlps!==other.p_zlps) return 0;
    if(p_retries!==other.p_retries) return 0;
    if(p_bytes!==other.p_bytes) return 0;
    if(p_completed!==other.p_completed) return 0;
    if(p_packets!==other.p_packets) return 0;
    if(p_codes!==other.p_codes) return 0;
    if(p_toggles!==other.p_toggles) return 0;
    if(p_owners!==other.p_owners) return 0;
    if(p_history!==other.p_history) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.hub_calendar(p_entries,
      p_share_slots,
      p_first_frame,
      p_overrun_slot,
      p_schedule,
      p_frames,
      p_ticks_per_slot,
      p_slots_used,
      p_addresses,
      p_endpoints,
      p_reads,
      p_sizes,
      p_lengths,
      p_zlps,
      p_retries,
      p_bytes,
      p_completed,
      p_packets,
      p_codes,
      p_toggles,
      p_owners,
      p_history,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_hub_calendar_cmd) usb20_hub_calendar_seq;

class usb20_fs_suspend_resume_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_fs_suspend_resume_cmd)
  time p_quiet_time; // input
  time p_resume_time; // input
  int unsigned p_first_frame; // input
  int unsigned p_status; // output
  function new(string name="usb20_fs_suspend_resume_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_fs_suspend_resume_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_quiet_time=src.p_quiet_time;
    p_resume_time=src.p_resume_time;
    p_first_frame=src.p_first_frame;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_fs_suspend_resume_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_quiet_time!==other.p_quiet_time) return 0;
    if(p_resume_time!==other.p_resume_time) return 0;
    if(p_first_frame!==other.p_first_frame) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.fs_suspend_resume(p_quiet_time,
      p_resume_time,
      p_first_frame,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_fs_suspend_resume_cmd) usb20_fs_suspend_resume_seq;

class usb20_hs_suspend_resume_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_hs_suspend_resume_cmd)
  time p_quiet_time; // input
  time p_resume_time; // input
  int unsigned p_first_frame; // input
  int unsigned p_status; // output
  function new(string name="usb20_hs_suspend_resume_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_hs_suspend_resume_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_quiet_time=src.p_quiet_time;
    p_resume_time=src.p_resume_time;
    p_first_frame=src.p_first_frame;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_hs_suspend_resume_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_quiet_time!==other.p_quiet_time) return 0;
    if(p_resume_time!==other.p_resume_time) return 0;
    if(p_first_frame!==other.p_first_frame) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.hs_suspend_resume(p_quiet_time,
      p_resume_time,
      p_first_frame,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_hs_suspend_resume_cmd) usb20_hs_suspend_resume_seq;

class usb20_fs_wait_remote_wakeup_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_fs_wait_remote_wakeup_cmd)
  time p_wait_time; // input
  time p_resume_time; // input
  int unsigned p_first_frame; // input
  int unsigned p_status; // output
  function new(string name="usb20_fs_wait_remote_wakeup_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_fs_wait_remote_wakeup_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_wait_time=src.p_wait_time;
    p_resume_time=src.p_resume_time;
    p_first_frame=src.p_first_frame;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_fs_wait_remote_wakeup_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_wait_time!==other.p_wait_time) return 0;
    if(p_resume_time!==other.p_resume_time) return 0;
    if(p_first_frame!==other.p_first_frame) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.fs_wait_remote_wakeup(p_wait_time,
      p_resume_time,
      p_first_frame,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_fs_wait_remote_wakeup_cmd) usb20_fs_wait_remote_wakeup_seq;

class usb20_hs_wait_remote_wakeup_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_hs_wait_remote_wakeup_cmd)
  time p_wait_time; // input
  time p_resume_time; // input
  int unsigned p_first_frame; // input
  int unsigned p_status; // output
  function new(string name="usb20_hs_wait_remote_wakeup_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_hs_wait_remote_wakeup_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_wait_time=src.p_wait_time;
    p_resume_time=src.p_resume_time;
    p_first_frame=src.p_first_frame;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_hs_wait_remote_wakeup_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_wait_time!==other.p_wait_time) return 0;
    if(p_resume_time!==other.p_resume_time) return 0;
    if(p_first_frame!==other.p_first_frame) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.hs_wait_remote_wakeup(p_wait_time,
      p_resume_time,
      p_first_frame,
      p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_hs_wait_remote_wakeup_cmd) usb20_hs_wait_remote_wakeup_seq;

class usb20_host_reset_negotiate_cmd extends usb20_service_item;
  `uvm_object_utils(usb20_host_reset_negotiate_cmd)
  time p_reset_time;
  bit p_root_port;
  int unsigned p_status;
  function new(string name="usb20_host_reset_negotiate_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    usb20_host_reset_negotiate_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_reset_time=src.p_reset_time;
    p_root_port=src.p_root_port;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    usb20_host_reset_negotiate_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_reset_time===other.p_reset_time && p_root_port==other.p_root_port &&
           p_status==other.p_status && super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual usb20_if bus);
    bus.host_reset_negotiate(p_reset_time,p_root_port,p_status);
    status=p_status;
  endtask
endclass
typedef usb20_service_seq #(usb20_host_reset_negotiate_cmd) usb20_host_reset_negotiate_seq;
