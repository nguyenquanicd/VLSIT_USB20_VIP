class usb20_seq extends uvm_sequence #(usb20_item);
  `uvm_object_utils(usb20_seq)
  usb20_item transaction;
  function new(string name="usb20_seq"); super.new(name); endfunction
  task body();
    if(transaction==null) transaction=usb20_item::type_id::create("transaction");
    start_item(transaction); finish_item(transaction);
  endtask
endclass
