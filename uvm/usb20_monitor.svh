class usb20_monitor extends uvm_monitor;
  `uvm_component_utils(usb20_monitor)
  usb20_cfg cfg;
  uvm_analysis_port #(usb20_sample) samples;
  function new(string name,uvm_component parent);
    super.new(name,parent); samples=new("samples",this);
  endfunction
  task run_phase(uvm_phase phase);
    usb20_sample pkt;
    forever begin
      @(cfg.vif.mon);
      if(cfg.vif.mon.rst_n!==1) continue;
      pkt=usb20_sample::type_id::create("pkt");
      pkt.stamp=$time;
      pkt.dp_out=cfg.vif.mon.dp_out;
      pkt.dm_out=cfg.vif.mon.dm_out;
      pkt.oe=cfg.vif.mon.oe;
      pkt.dp_in=cfg.vif.mon.dp_in;
      pkt.dm_in=cfg.vif.mon.dm_in;
      samples.write(pkt);
    end
  endtask
endclass
