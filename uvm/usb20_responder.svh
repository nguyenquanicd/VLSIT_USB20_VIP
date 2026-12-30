// SPDX-License-Identifier: Apache-2.0
class usb20_responder extends uvm_component;
  `uvm_component_utils(usb20_responder)
  virtual usb20_responder_if vif;
  uvm_analysis_port #(usb20_responder_pkg::packet) observed;
  function new(string name,uvm_component parent);
    super.new(name,parent);
    observed=new("observed",this);
  endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(!uvm_config_db #(virtual usb20_responder_if)::get(this,"","vif",vif))
      `uvm_fatal("VIF","Missing usb20_responder_if")
  endfunction
  task post(usb20_responder_pkg::packet response);
    vif.replies.put(response);
  endtask
  task run_phase(uvm_phase phase);
    usb20_responder_pkg::packet p;
    fork
      vif.serve();
      forever begin
        vif.requests.get(p);
        observed.write(p);
      end
    join
  endtask
endclass
