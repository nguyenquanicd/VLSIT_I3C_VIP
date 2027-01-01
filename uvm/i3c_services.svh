// SPDX-License-Identifier: Apache-2.0
// Commands execute in the active driver under its reset and timeout policy.
virtual class i3c_service_item extends i3c_item;
  function new(string name="i3c_service_item");
    super.new(name);
    extended_mode=1;
  endfunction
  pure virtual task execute(virtual i3c_if bus);
endclass

class i3c_service_seq #(type CMD=i3c_item) extends uvm_sequence #(i3c_item);
  typedef i3c_service_seq #(CMD) self_t;
  `uvm_object_param_utils(self_t)
  CMD command;
  function new(string name="i3c_service_seq");
    super.new(name);
    command=CMD::type_id::create("command");
  endfunction
  virtual task body();
    if(command==null) `uvm_fatal("SERVICE","Missing command")
    start_item(command);
    finish_item(command);
  endtask
endclass

class i3c_ccc_write_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_ccc_write_cmd)
  bit [7:0] p_cmd; // input
  bit [6:0] p_dest; // input
  bit [7:0] p_payload[$]; // input
  bit p_ack; // output
  function new(string name="i3c_ccc_write_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_ccc_write_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_cmd=src.p_cmd;
    p_dest=src.p_dest;
    p_payload=src.p_payload;
    p_ack=src.p_ack;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_ccc_write_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_cmd!==other.p_cmd) return 0;
    if(p_dest!==other.p_dest) return 0;
    if(p_payload!==other.p_payload) return 0;
    if(p_ack!==other.p_ack) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.ccc_write(p_cmd,
      p_dest,
      p_payload,
      p_ack);
    if(!p_ack) status=2;
  endtask
endclass
typedef i3c_service_seq #(i3c_ccc_write_cmd) i3c_ccc_write_seq;

class i3c_set_bridge_targets_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_set_bridge_targets_cmd)
  logic [6:0] p_bridge;
  i3c_topology_pkg::bridge_targets_t p_targets;

  function new(string name="i3c_set_bridge_targets_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_set_bridge_targets_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_bridge=src.p_bridge;
    p_targets=src.p_targets;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_set_bridge_targets_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_bridge===other.p_bridge && p_targets===other.p_targets &&
           super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.set_bridge_targets(p_bridge,p_targets,status);
  endtask
endclass
typedef i3c_service_seq #(i3c_set_bridge_targets_cmd) i3c_set_bridge_targets_seq;

class i3c_set_routes_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_set_routes_cmd)
  logic [6:0] p_manager;
  i3c_topology_pkg::routing_entries_t p_routes;

  function new(string name="i3c_set_routes_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_set_routes_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_manager=src.p_manager;
    p_routes=src.p_routes;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_set_routes_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_manager===other.p_manager && p_routes===other.p_routes &&
           super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.set_routes(p_manager,p_routes,status);
  endtask
endclass
typedef i3c_service_seq #(i3c_set_routes_cmd) i3c_set_routes_seq;

class i3c_read_virtual_caps_cmd extends i3c_service_item;
  bit [6:0] p_addr;
  i3c_topology_pkg::virtual_caps_t p_caps;
  `uvm_object_utils_begin(i3c_read_virtual_caps_cmd)
    `uvm_field_int(p_addr,UVM_DEFAULT)
    `uvm_field_int(p_caps,UVM_DEFAULT)
  `uvm_object_utils_end
  function new(string name="i3c_read_virtual_caps_cmd");
    super.new(name);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.read_virtual_caps(p_addr,p_caps,status);
  endtask
endclass
typedef i3c_service_seq #(i3c_read_virtual_caps_cmd) i3c_read_virtual_caps_seq;

class i3c_vendor_test_mode_cmd extends i3c_service_item;
  bit p_enable,p_ack;
  `uvm_object_utils_begin(i3c_vendor_test_mode_cmd)
    `uvm_field_int(p_enable,UVM_DEFAULT)
    `uvm_field_int(p_ack,UVM_DEFAULT)
  `uvm_object_utils_end
  function new(string name="i3c_vendor_test_mode_cmd");
    super.new(name);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.set_vendor_test_mode(p_enable,p_ack);
    if(!p_ack) status=2;
  endtask
endclass
typedef i3c_service_seq #(i3c_vendor_test_mode_cmd) i3c_vendor_test_mode_seq;

class i3c_read_test_pattern_cmd extends i3c_service_item;
  bit [6:0] p_addr;
  int unsigned p_byte_count=4;
  logic [31:0] p_pattern;
  `uvm_object_utils_begin(i3c_read_test_pattern_cmd)
    `uvm_field_int(p_addr,UVM_DEFAULT)
    `uvm_field_int(p_byte_count,UVM_DEFAULT)
    `uvm_field_int(p_pattern,UVM_DEFAULT)
  `uvm_object_utils_end
  function new(string name="i3c_read_test_pattern_cmd");
    super.new(name);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.read_test_pattern(p_addr,p_byte_count,p_pattern,status);
  endtask
endclass
typedef i3c_service_seq #(i3c_read_test_pattern_cmd) i3c_read_test_pattern_seq;

class i3c_pending_read_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_pending_read_cmd)
  bit [127:0] p_allowed;
  int unsigned p_max_ibi_bytes=16,p_max_read_bytes=256,p_attempts=3;
  int unsigned p_ibi_budget=4096,p_read_budget=8192,p_ibi_status;
  bit p_use_hdr_bt,p_use_hdr_ddr,p_crc32;
  logic [7:0] p_hdr_format=0;
  logic [31:0] p_hdr_command=0;
  time p_hdr_exit_hold=40ns;
  bt_status_t p_hdr_status;
  i3c_topology_pkg::pending_read_notice_t p_notice;
  logic [7:0] p_data[$];

  function new(string name="i3c_pending_read_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_pending_read_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_allowed=src.p_allowed;
    p_max_ibi_bytes=src.p_max_ibi_bytes;
    p_max_read_bytes=src.p_max_read_bytes;
    p_attempts=src.p_attempts;
    p_ibi_budget=src.p_ibi_budget;
    p_read_budget=src.p_read_budget;
    p_ibi_status=src.p_ibi_status;
    p_use_hdr_bt=src.p_use_hdr_bt;
    p_use_hdr_ddr=src.p_use_hdr_ddr;
    p_crc32=src.p_crc32;
    p_hdr_format=src.p_hdr_format;
    p_hdr_command=src.p_hdr_command;
    p_hdr_exit_hold=src.p_hdr_exit_hold;
    p_hdr_status=src.p_hdr_status;
    p_notice=src.p_notice;
    p_data=src.p_data;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_pending_read_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_allowed===other.p_allowed && p_max_ibi_bytes===other.p_max_ibi_bytes &&
           p_max_read_bytes===other.p_max_read_bytes && p_attempts===other.p_attempts &&
           p_ibi_budget===other.p_ibi_budget && p_read_budget===other.p_read_budget &&
           p_use_hdr_bt===other.p_use_hdr_bt && p_use_hdr_ddr===other.p_use_hdr_ddr &&
           p_crc32===other.p_crc32 &&
           p_hdr_format===other.p_hdr_format && p_hdr_command===other.p_hdr_command &&
           p_hdr_exit_hold===other.p_hdr_exit_hold && p_hdr_status===other.p_hdr_status &&
           p_ibi_status===other.p_ibi_status && p_notice.source===other.p_notice.source &&
           p_notice.mdb===other.p_notice.mdb &&
           p_notice.context_truncated===other.p_notice.context_truncated &&
           p_notice.context_bytes===other.p_notice.context_bytes && p_data===other.p_data &&
           super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    p_data.delete();
    p_ibi_status=1;
    p_hdr_status=BT_BAD_ARGUMENT;
    p_notice.source='x; p_notice.mdb='x; p_notice.context_bytes.delete();
    p_notice.context_truncated=0;
    status=1;
    if(!p_max_read_bytes || (p_use_hdr_bt && p_use_hdr_ddr) ||
       (p_use_hdr_ddr && ($isunknown(p_hdr_command) || p_hdr_command[31:8]!=0 ||
                        !p_hdr_command[7])) ||
       (!p_use_hdr_bt && !p_use_hdr_ddr && !p_attempts) ||
       (!p_use_hdr_ddr && !p_read_budget)) return;
    bus.receive_pending_read(p_allowed,p_max_ibi_bytes,p_ibi_budget,p_notice,p_ibi_status);
    status=p_ibi_status;
    if(i3c_topology_pkg::is_pending_read_mdb(p_notice.mdb)) begin
      if(p_use_hdr_bt) begin
        bus.fetch_pending_read_hdr_bt(p_notice,p_hdr_format,p_hdr_command,p_crc32,
                                     p_max_read_bytes,p_read_budget,p_hdr_exit_hold,p_data,p_hdr_status);
        status=int'(p_hdr_status);
      end else if(p_use_hdr_ddr)
        bus.fetch_pending_read_hdr_ddr(p_notice,p_hdr_command[7:0],p_max_read_bytes,p_data,status);
      else bus.fetch_pending_read_sdr(p_notice,p_max_read_bytes,p_attempts,p_read_budget,p_data,status);
    end
  endtask
endclass
typedef i3c_service_seq #(i3c_pending_read_cmd) i3c_pending_read_seq;

class i3c_assign_addresses_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_assign_addresses_cmd)
  bit [6:0] p_addresses[$]; // input
  logic [63:0] p_identities[$]; // output
  function new(string name="i3c_assign_addresses_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_assign_addresses_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addresses=src.p_addresses;
    p_identities=src.p_identities;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_assign_addresses_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addresses!==other.p_addresses) return 0;
    if(p_identities!==other.p_identities) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.assign_addresses(p_addresses,
      p_identities);
  endtask
endclass
typedef i3c_service_seq #(i3c_assign_addresses_cmd) i3c_assign_addresses_seq;

class i3c_accept_event_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_accept_event_cmd)
  bit p_accept; // input
  int unsigned p_max_bytes; // input
  bit[7:0] p_header; // output
  logic[7:0] p_payload[$]; // output
  function new(string name="i3c_accept_event_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_accept_event_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_accept=src.p_accept;
    p_max_bytes=src.p_max_bytes;
    p_header=src.p_header;
    p_payload=src.p_payload;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_accept_event_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_accept!==other.p_accept) return 0;
    if(p_max_bytes!==other.p_max_bytes) return 0;
    if(p_header!==other.p_header) return 0;
    if(p_payload!==other.p_payload) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.accept_event(p_accept,
      p_max_bytes,
      p_header,
      p_payload);
  endtask
endclass
typedef i3c_service_seq #(i3c_accept_event_cmd) i3c_accept_event_seq;

class i3c_discover_hdr_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_discover_hdr_cmd)
  bit[6:0] p_address; // input
  bit p_supported; // output
  function new(string name="i3c_discover_hdr_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_discover_hdr_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_address=src.p_address;
    p_supported=src.p_supported;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_discover_hdr_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_address!==other.p_address) return 0;
    if(p_supported!==other.p_supported) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.discover_hdr(p_address,
      p_supported);
  endtask
endclass
typedef i3c_service_seq #(i3c_discover_hdr_cmd) i3c_discover_hdr_seq;

class i3c_managed_ddr_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_managed_ddr_cmd)
  byte unsigned p_opcode; // input
  bit[6:0] p_address; // input
  bit[15:0] p_data[$]; // inout
  int p_status; // output
  function new(string name="i3c_managed_ddr_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_managed_ddr_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_opcode=src.p_opcode;
    p_address=src.p_address;
    p_data=src.p_data;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_managed_ddr_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_opcode!==other.p_opcode) return 0;
    if(p_address!==other.p_address) return 0;
    if(p_data!==other.p_data) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.managed_ddr(p_opcode,
      p_address,
      p_data,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_managed_ddr_cmd) i3c_managed_ddr_seq;

class i3c_flow_ddr_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_flow_ddr_cmd)
  byte unsigned p_opcode; // input
  bit[6:0] p_address; // input
  bit p_write_ack; // input
  bit p_early; // input
  bit p_crc_after_stop; // input
  int unsigned p_max_read; // input
  bit[15:0] p_data[$]; // inout
  int unsigned p_transferred; // output
  int unsigned p_status; // output
  function new(string name="i3c_flow_ddr_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_flow_ddr_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_opcode=src.p_opcode;
    p_address=src.p_address;
    p_write_ack=src.p_write_ack;
    p_early=src.p_early;
    p_crc_after_stop=src.p_crc_after_stop;
    p_max_read=src.p_max_read;
    p_data=src.p_data;
    p_transferred=src.p_transferred;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_flow_ddr_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_opcode!==other.p_opcode) return 0;
    if(p_address!==other.p_address) return 0;
    if(p_write_ack!==other.p_write_ack) return 0;
    if(p_early!==other.p_early) return 0;
    if(p_crc_after_stop!==other.p_crc_after_stop) return 0;
    if(p_max_read!==other.p_max_read) return 0;
    if(p_data!==other.p_data) return 0;
    if(p_transferred!==other.p_transferred) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.flow_ddr(p_opcode,
      p_address,
      p_write_ack,
      p_early,
      p_crc_after_stop,
      p_max_read,
      p_data,
      p_transferred,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_flow_ddr_cmd) i3c_flow_ddr_seq;

class i3c_endxfer_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_endxfer_cmd)
  bit p_broadcast; // input
  bit p_rd; // input
  bit[6:0] p_address; // input
  byte unsigned p_subcommand; // input
  byte unsigned p_value; // inout
  bit p_ok; // output
  function new(string name="i3c_endxfer_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_endxfer_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_broadcast=src.p_broadcast;
    p_rd=src.p_rd;
    p_address=src.p_address;
    p_subcommand=src.p_subcommand;
    p_value=src.p_value;
    p_ok=src.p_ok;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_endxfer_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_broadcast!==other.p_broadcast) return 0;
    if(p_rd!==other.p_rd) return 0;
    if(p_address!==other.p_address) return 0;
    if(p_subcommand!==other.p_subcommand) return 0;
    if(p_value!==other.p_value) return 0;
    if(p_ok!==other.p_ok) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.endxfer(p_broadcast,
      p_rd,
      p_address,
      p_subcommand,
      p_value,
      p_ok);
    if(!p_ok) status=2;
  endtask
endclass
typedef i3c_service_seq #(i3c_endxfer_cmd) i3c_endxfer_seq;

class i3c_set_endxfer_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_set_endxfer_cmd)
  bit p_broadcast; // input
  bit[6:0] p_address; // input
  byte unsigned p_setting; // input
  bit p_ok; // output
  function new(string name="i3c_set_endxfer_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_set_endxfer_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_broadcast=src.p_broadcast;
    p_address=src.p_address;
    p_setting=src.p_setting;
    p_ok=src.p_ok;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_set_endxfer_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_broadcast!==other.p_broadcast) return 0;
    if(p_address!==other.p_address) return 0;
    if(p_setting!==other.p_setting) return 0;
    if(p_ok!==other.p_ok) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.set_endxfer(p_broadcast,
      p_address,
      p_setting,
      p_ok);
    if(!p_ok) status=2;
  endtask
endclass
typedef i3c_service_seq #(i3c_set_endxfer_cmd) i3c_set_endxfer_seq;

class i3c_configured_ddr_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_configured_ddr_cmd)
  byte unsigned p_opcode; // input
  bit[6:0] p_address; // input
  byte unsigned p_setting; // input
  bit p_write_ack; // input
  bit p_early; // input
  int unsigned p_max_read; // input
  bit[15:0] p_words[$]; // inout
  int unsigned p_count; // output
  int unsigned p_status; // output
  function new(string name="i3c_configured_ddr_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_configured_ddr_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_opcode=src.p_opcode;
    p_address=src.p_address;
    p_setting=src.p_setting;
    p_write_ack=src.p_write_ack;
    p_early=src.p_early;
    p_max_read=src.p_max_read;
    p_words=src.p_words;
    p_count=src.p_count;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_configured_ddr_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_opcode!==other.p_opcode) return 0;
    if(p_address!==other.p_address) return 0;
    if(p_setting!==other.p_setting) return 0;
    if(p_write_ack!==other.p_write_ack) return 0;
    if(p_early!==other.p_early) return 0;
    if(p_max_read!==other.p_max_read) return 0;
    if(p_words!==other.p_words) return 0;
    if(p_count!==other.p_count) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.configured_ddr(p_opcode,
      p_address,
      p_setting,
      p_write_ack,
      p_early,
      p_max_read,
      p_words,
      p_count,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_configured_ddr_cmd) i3c_configured_ddr_seq;

// Keep a dependent series on one sequencer. Results are independent copies.
class i3c_chain_seq extends uvm_sequence #(i3c_item);
  `uvm_object_utils(i3c_chain_seq)
  i3c_item requests[$],results[$];
  bit stop_on_error=1;
  int first_error;
  function new(string name="i3c_chain_seq");
    super.new(name);
  endfunction
  virtual function void prepare_step(int unsigned index_in_chain,i3c_item q);
  endfunction
  virtual task body();
    i3c_item q;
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
      if(q.completion!=i3c_item::OK) begin
        if(first_error<0) first_error=i;
        if(stop_on_error || q.aborted) break;
      end
    end
    unlock();
  endtask
endclass

class i3c_daa_discover_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_daa_discover_cmd)
  bit [6:0] p_addresses[$]; // input
  bit [127:0] p_occupied; // input
  logic [63:0] p_identities[$]; // output
  int unsigned p_status; // output
  function new(string name="i3c_daa_discover_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_daa_discover_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_addresses=src.p_addresses;
    p_occupied=src.p_occupied;
    p_identities=src.p_identities;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_daa_discover_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_addresses!==other.p_addresses) return 0;
    if(p_occupied!==other.p_occupied) return 0;
    if(p_identities!==other.p_identities) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.daa_discover(p_addresses,
      p_occupied,
      p_identities,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_daa_discover_cmd) i3c_daa_discover_seq;

class i3c_ccc_identity_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_ccc_identity_cmd)
  bit [6:0] p_dest; // input
  logic [63:0] p_identity; // output
  int unsigned p_status; // output
  function new(string name="i3c_ccc_identity_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_ccc_identity_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_dest=src.p_dest;
    p_identity=src.p_identity;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_ccc_identity_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_dest!==other.p_dest) return 0;
    if(p_identity!==other.p_identity) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.ccc_identity(p_dest,
      p_identity,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_ccc_identity_cmd) i3c_ccc_identity_seq;

class i3c_get_status_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_get_status_cmd)
  bit [6:0] p_dest; // input
  logic [15:0] p_status_word; // output
  int unsigned p_status; // output
  function new(string name="i3c_get_status_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_get_status_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_dest=src.p_dest;
    p_status_word=src.p_status_word;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_get_status_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_dest!==other.p_dest) return 0;
    if(p_status_word!==other.p_status_word) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.get_status(p_dest,
      p_status_word,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_get_status_cmd) i3c_get_status_seq;

class i3c_length_limit_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_length_limit_cmd)
  bit p_query,p_read_limit,p_broadcast,p_include_ibi;
  bit [6:0] p_dest;
  logic [15:0] p_length,p_reported_length;
  logic [7:0] p_ibi_length,p_reported_ibi;
  bit p_has_ibi;
  int unsigned p_status;
  function new(string name="i3c_length_limit_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_length_limit_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_query=src.p_query; p_read_limit=src.p_read_limit; p_broadcast=src.p_broadcast;
    p_include_ibi=src.p_include_ibi; p_dest=src.p_dest;
    p_length=src.p_length; p_ibi_length=src.p_ibi_length;
    p_reported_length=src.p_reported_length; p_reported_ibi=src.p_reported_ibi;
    p_has_ibi=src.p_has_ibi; p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_length_limit_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if({p_query,p_read_limit,p_broadcast,p_include_ibi,p_dest,p_length,p_ibi_length,
        p_reported_length,p_reported_ibi,p_has_ibi,p_status}!==
       {other.p_query,other.p_read_limit,other.p_broadcast,other.p_include_ibi,other.p_dest,
        other.p_length,other.p_ibi_length,other.p_reported_length,other.p_reported_ibi,
        other.p_has_ibi,other.p_status}) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.length_limit(p_query,p_read_limit,p_broadcast,p_dest,p_length,p_include_ibi,p_ibi_length,
                     p_reported_length,p_reported_ibi,p_has_ibi,p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_length_limit_cmd) i3c_length_limit_seq;

class i3c_set_dynamic_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_set_dynamic_cmd)
  bit p_from_static; // input
  bit [6:0] p_dest; // input
  bit [6:0] p_new_addr; // input
  bit [127:0] p_occupied; // input
  int unsigned p_status; // output
  function new(string name="i3c_set_dynamic_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_set_dynamic_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_from_static=src.p_from_static;
    p_dest=src.p_dest;
    p_new_addr=src.p_new_addr;
    p_occupied=src.p_occupied;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_set_dynamic_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_from_static!==other.p_from_static) return 0;
    if(p_dest!==other.p_dest) return 0;
    if(p_new_addr!==other.p_new_addr) return 0;
    if(p_occupied!==other.p_occupied) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.set_dynamic(p_from_static,
      p_dest,
      p_new_addr,
      p_occupied,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_set_dynamic_cmd) i3c_set_dynamic_seq;

class i3c_receive_event_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_receive_event_cmd)
  bit p_mode0; // Decode Mode 0 timestamps when configured for the source.
  bit [7:0] p_timing_frequency[bit [6:0]]; // GETXTIME frequency by address.
  time p_mdb_stall;
  i3c_topology_pkg::mode0_timestamp_t p_timestamp;
  bit [127:0] p_allowed; // input
  bit [127:0] p_with_data; // input
  bit p_allow_join; // input
  int unsigned p_max_bytes; // input
  int unsigned p_budget; // input
  logic [7:0] p_header; // output
  logic [7:0] p_payload[$]; // output
  int unsigned p_status; // output
  function new(string name="i3c_receive_event_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_receive_event_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_allowed=src.p_allowed;
    p_with_data=src.p_with_data;
    p_allow_join=src.p_allow_join;
    p_mode0=src.p_mode0;
    p_timing_frequency=src.p_timing_frequency;
    p_mdb_stall=src.p_mdb_stall;
    p_timestamp=src.p_timestamp;
    p_max_bytes=src.p_max_bytes;
    p_budget=src.p_budget;
    p_header=src.p_header;
    p_payload=src.p_payload;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_receive_event_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_allowed!==other.p_allowed) return 0;
    if(p_with_data!==other.p_with_data) return 0;
    if(p_allow_join!==other.p_allow_join) return 0;
    if(p_mode0!=other.p_mode0 || p_mdb_stall!=other.p_mdb_stall ||
       p_timestamp.present!=other.p_timestamp.present || p_timestamp.valid!=other.p_timestamp.valid ||
       p_timestamp.overflow!=other.p_timestamp.overflow ||
       p_timestamp.used_nominal_frequency!=other.p_timestamp.used_nominal_frequency ||
       p_timestamp.tc1!==other.p_timestamp.tc1 || p_timestamp.tc2!==other.p_timestamp.tc2 ||
       p_timestamp.event_ns!=other.p_timestamp.event_ns ||
       p_timing_frequency.num()!=other.p_timing_frequency.num()) return 0;
    foreach(p_timing_frequency[a])
      if(!other.p_timing_frequency.exists(a) || p_timing_frequency[a]!=other.p_timing_frequency[a]) return 0;
    if(p_max_bytes!==other.p_max_bytes) return 0;
    if(p_budget!==other.p_budget) return 0;
    if(p_header!==other.p_header) return 0;
    if(p_payload!==other.p_payload) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    i3c_topology_pkg::mode0_ibi_capture capture;
    p_timestamp='{default:0};
    if(p_mode0) begin
      capture=new();
      capture.mdb_stall=p_mdb_stall;
    end
    bus.receive_event(p_allowed,
      p_with_data,
      p_allow_join,
      p_max_bytes,
      p_budget,
      p_header,
      p_payload,
      p_status,'0,capture);
    if(p_mode0 && (p_status inside {0,4}) && p_header[0]===1'b1) begin
      logic [7:0] frequency;
      frequency='x;
      if(p_timing_frequency.exists(p_header[7:1])) frequency=p_timing_frequency[p_header[7:1]];
      p_timestamp=i3c_topology_pkg::decode_mode0_timestamp(p_payload,capture.ack_ns,capture.mdb_t_ns,frequency);
    end
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_receive_event_cmd) i3c_receive_event_seq;

class i3c_arbitrated_sdr_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_arbitrated_sdr_cmd)
  bit [6:0] p_dest; // input
  bit p_rd; // input
  logic [7:0] p_outgoing[$]; // input
  int unsigned p_read_count; // input
  bit [127:0] p_allowed; // input
  bit [127:0] p_with_data; // input
  bit p_allow_join; // input
  int unsigned p_max_bytes; // input
  int unsigned p_attempts; // input
  int unsigned p_budget; // input
  logic [7:0] p_incoming[$]; // output
  logic [7:0] p_event_headers[$]; // output
  logic [7:0] p_event_bytes[$]; // output
  int unsigned p_event_lengths[$]; // output
  int unsigned p_event_codes[$]; // output
  int unsigned p_loss_bits[$]; // output
  int unsigned p_transferred; // output
  int unsigned p_status; // output
  function new(string name="i3c_arbitrated_sdr_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_arbitrated_sdr_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_dest=src.p_dest;
    p_rd=src.p_rd;
    p_outgoing=src.p_outgoing;
    p_read_count=src.p_read_count;
    p_allowed=src.p_allowed;
    p_with_data=src.p_with_data;
    p_allow_join=src.p_allow_join;
    p_max_bytes=src.p_max_bytes;
    p_attempts=src.p_attempts;
    p_budget=src.p_budget;
    p_incoming=src.p_incoming;
    p_event_headers=src.p_event_headers;
    p_event_bytes=src.p_event_bytes;
    p_event_lengths=src.p_event_lengths;
    p_event_codes=src.p_event_codes;
    p_loss_bits=src.p_loss_bits;
    p_transferred=src.p_transferred;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_arbitrated_sdr_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_dest!==other.p_dest) return 0;
    if(p_rd!==other.p_rd) return 0;
    if(p_outgoing!==other.p_outgoing) return 0;
    if(p_read_count!==other.p_read_count) return 0;
    if(p_allowed!==other.p_allowed) return 0;
    if(p_with_data!==other.p_with_data) return 0;
    if(p_allow_join!==other.p_allow_join) return 0;
    if(p_max_bytes!==other.p_max_bytes) return 0;
    if(p_attempts!==other.p_attempts) return 0;
    if(p_budget!==other.p_budget) return 0;
    if(p_incoming!==other.p_incoming) return 0;
    if(p_event_headers!==other.p_event_headers) return 0;
    if(p_event_bytes!==other.p_event_bytes) return 0;
    if(p_event_lengths!==other.p_event_lengths) return 0;
    if(p_event_codes!==other.p_event_codes) return 0;
    if(p_loss_bits!==other.p_loss_bits) return 0;
    if(p_transferred!==other.p_transferred) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.arbitrated_sdr(p_dest,
      p_rd,
      p_outgoing,
      p_read_count,
      p_allowed,
      p_with_data,
      p_allow_join,
      p_max_bytes,
      p_attempts,
      p_budget,
      p_incoming,
      p_event_headers,
      p_event_bytes,
      p_event_lengths,
      p_event_codes,
      p_loss_bits,
      p_transferred,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_arbitrated_sdr_cmd) i3c_arbitrated_sdr_seq;


class i3c_join_discover_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_join_discover_cmd)
  bit [127:0] p_candidates; // input
  bit [127:0] p_occupied; // input
  bit [127:0] p_allowed; // input
  bit [127:0] p_with_data; // input
  bit p_wait_for_join; // input
  int unsigned p_max_bytes; // input
  int unsigned p_attempts; // input
  int unsigned p_budget; // input
  bit [6:0] p_assigned[$]; // output
  logic [63:0] p_identities[$]; // output
  bit [127:0] p_reserved; // output
  logic [7:0] p_event_headers[$]; // output
  logic [7:0] p_event_bytes[$]; // output
  int unsigned p_event_lengths[$]; // output
  int unsigned p_event_codes[$]; // output
  int unsigned p_loss_bits[$]; // output
  int unsigned p_status; // output
  function new(string name="i3c_join_discover_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_join_discover_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_candidates=src.p_candidates;
    p_occupied=src.p_occupied;
    p_allowed=src.p_allowed;
    p_with_data=src.p_with_data;
    p_wait_for_join=src.p_wait_for_join;
    p_max_bytes=src.p_max_bytes;
    p_attempts=src.p_attempts;
    p_budget=src.p_budget;
    p_assigned=src.p_assigned;
    p_identities=src.p_identities;
    p_reserved=src.p_reserved;
    p_event_headers=src.p_event_headers;
    p_event_bytes=src.p_event_bytes;
    p_event_lengths=src.p_event_lengths;
    p_event_codes=src.p_event_codes;
    p_loss_bits=src.p_loss_bits;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_join_discover_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_candidates!==other.p_candidates) return 0;
    if(p_occupied!==other.p_occupied) return 0;
    if(p_allowed!==other.p_allowed) return 0;
    if(p_with_data!==other.p_with_data) return 0;
    if(p_wait_for_join!==other.p_wait_for_join) return 0;
    if(p_max_bytes!==other.p_max_bytes) return 0;
    if(p_attempts!==other.p_attempts) return 0;
    if(p_budget!==other.p_budget) return 0;
    if(p_assigned!==other.p_assigned) return 0;
    if(p_identities!==other.p_identities) return 0;
    if(p_reserved!==other.p_reserved) return 0;
    if(p_event_headers!==other.p_event_headers) return 0;
    if(p_event_bytes!==other.p_event_bytes) return 0;
    if(p_event_lengths!==other.p_event_lengths) return 0;
    if(p_event_codes!==other.p_event_codes) return 0;
    if(p_loss_bits!==other.p_loss_bits) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.join_discover(p_candidates,
      p_occupied,
      p_allowed,
      p_with_data,
      p_wait_for_join,
      p_max_bytes,
      p_attempts,
      p_budget,
      p_assigned,
      p_identities,
      p_reserved,
      p_event_headers,
      p_event_bytes,
      p_event_lengths,
      p_event_codes,
      p_loss_bits,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_join_discover_cmd) i3c_join_discover_seq;


class i3c_remap_dynamic_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_remap_dynamic_cmd)
  bit [6:0] p_original[$]; // input
  bit [6:0] p_desired[$]; // input
  logic [63:0] p_identities[$]; // input
  bit [127:0] p_occupied; // input
  bit [127:0] p_spares; // input
  bit p_execute_plan; // input
  int unsigned p_budget; // input
  int unsigned p_owners[$]; // output
  bit [6:0] p_destinations[$]; // output
  bit [6:0] p_current[$]; // output
  bit [127:0] p_reserved; // output
  int unsigned p_completed; // output
  int unsigned p_status; // output
  function new(string name="i3c_remap_dynamic_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_remap_dynamic_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_original=src.p_original;
    p_desired=src.p_desired;
    p_identities=src.p_identities;
    p_occupied=src.p_occupied;
    p_spares=src.p_spares;
    p_execute_plan=src.p_execute_plan;
    p_budget=src.p_budget;
    p_owners=src.p_owners;
    p_destinations=src.p_destinations;
    p_current=src.p_current;
    p_reserved=src.p_reserved;
    p_completed=src.p_completed;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_remap_dynamic_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_original!==other.p_original) return 0;
    if(p_desired!==other.p_desired) return 0;
    if(p_identities!==other.p_identities) return 0;
    if(p_occupied!==other.p_occupied) return 0;
    if(p_spares!==other.p_spares) return 0;
    if(p_execute_plan!==other.p_execute_plan) return 0;
    if(p_budget!==other.p_budget) return 0;
    if(p_owners!==other.p_owners) return 0;
    if(p_destinations!==other.p_destinations) return 0;
    if(p_current!==other.p_current) return 0;
    if(p_reserved!==other.p_reserved) return 0;
    if(p_completed!==other.p_completed) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.remap_dynamic(p_original,
      p_desired,
      p_identities,
      p_occupied,
      p_spares,
      p_execute_plan,
      p_budget,
      p_owners,
      p_destinations,
      p_current,
      p_reserved,
      p_completed,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_remap_dynamic_cmd) i3c_remap_dynamic_seq;


class i3c_register_sdr_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_register_sdr_cmd)
  bit [6:0] p_dest; // input
  bit p_rd; // input
  longint unsigned p_offset; // input
  int unsigned p_pointer_bytes; // input
  bit p_lsb_first; // input
  logic [7:0] p_outgoing[$]; // input
  int unsigned p_read_count; // input
  bit [127:0] p_allowed; // input
  bit [127:0] p_with_data; // input
  bit p_allow_join; // input
  int unsigned p_max_bytes; // input
  int unsigned p_attempts; // input
  int unsigned p_budget; // input
  logic [7:0] p_incoming[$]; // output
  logic [7:0] p_event_headers[$]; // output
  logic [7:0] p_event_bytes[$]; // output
  int unsigned p_event_lengths[$]; // output
  int unsigned p_event_codes[$]; // output
  int unsigned p_loss_bits[$]; // output
  int unsigned p_pointer_sent; // output
  int unsigned p_transferred; // output
  int unsigned p_status; // output
  function new(string name="i3c_register_sdr_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_register_sdr_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_dest=src.p_dest;
    p_rd=src.p_rd;
    p_offset=src.p_offset;
    p_pointer_bytes=src.p_pointer_bytes;
    p_lsb_first=src.p_lsb_first;
    p_outgoing=src.p_outgoing;
    p_read_count=src.p_read_count;
    p_allowed=src.p_allowed;
    p_with_data=src.p_with_data;
    p_allow_join=src.p_allow_join;
    p_max_bytes=src.p_max_bytes;
    p_attempts=src.p_attempts;
    p_budget=src.p_budget;
    p_incoming=src.p_incoming;
    p_event_headers=src.p_event_headers;
    p_event_bytes=src.p_event_bytes;
    p_event_lengths=src.p_event_lengths;
    p_event_codes=src.p_event_codes;
    p_loss_bits=src.p_loss_bits;
    p_pointer_sent=src.p_pointer_sent;
    p_transferred=src.p_transferred;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_register_sdr_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_dest!==other.p_dest) return 0;
    if(p_rd!==other.p_rd) return 0;
    if(p_offset!==other.p_offset) return 0;
    if(p_pointer_bytes!==other.p_pointer_bytes) return 0;
    if(p_lsb_first!==other.p_lsb_first) return 0;
    if(p_outgoing!==other.p_outgoing) return 0;
    if(p_read_count!==other.p_read_count) return 0;
    if(p_allowed!==other.p_allowed) return 0;
    if(p_with_data!==other.p_with_data) return 0;
    if(p_allow_join!==other.p_allow_join) return 0;
    if(p_max_bytes!==other.p_max_bytes) return 0;
    if(p_attempts!==other.p_attempts) return 0;
    if(p_budget!==other.p_budget) return 0;
    if(p_incoming!==other.p_incoming) return 0;
    if(p_event_headers!==other.p_event_headers) return 0;
    if(p_event_bytes!==other.p_event_bytes) return 0;
    if(p_event_lengths!==other.p_event_lengths) return 0;
    if(p_event_codes!==other.p_event_codes) return 0;
    if(p_loss_bits!==other.p_loss_bits) return 0;
    if(p_pointer_sent!==other.p_pointer_sent) return 0;
    if(p_transferred!==other.p_transferred) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.register_sdr(p_dest,
      p_rd,
      p_offset,
      p_pointer_bytes,
      p_lsb_first,
      p_outgoing,
      p_read_count,
      p_allowed,
      p_with_data,
      p_allow_join,
      p_max_bytes,
      p_attempts,
      p_budget,
      p_incoming,
      p_event_headers,
      p_event_bytes,
      p_event_lengths,
      p_event_codes,
      p_loss_bits,
      p_pointer_sent,
      p_transferred,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_register_sdr_cmd) i3c_register_sdr_seq;


class i3c_identity_group_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_identity_group_cmd)
  bit [6:0] p_targets[$]; // input
  bit p_skip_nack; // input
  logic [63:0] p_identities[$]; // output
  int unsigned p_codes[$]; // output
  int unsigned p_completed; // output
  int unsigned p_status; // output
  function new(string name="i3c_identity_group_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_identity_group_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_targets=src.p_targets;
    p_skip_nack=src.p_skip_nack;
    p_identities=src.p_identities;
    p_codes=src.p_codes;
    p_completed=src.p_completed;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_identity_group_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_targets!==other.p_targets) return 0;
    if(p_skip_nack!==other.p_skip_nack) return 0;
    if(p_identities!==other.p_identities) return 0;
    if(p_codes!==other.p_codes) return 0;
    if(p_completed!==other.p_completed) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.identity_group(p_targets,
      p_skip_nack,
      p_identities,
      p_codes,
      p_completed,
      p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_identity_group_cmd) i3c_identity_group_seq;

class i3c_setaasa_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_setaasa_cmd)
  bit [6:0] p_targets[$];
  logic [47:0] p_expected_pids[$];
  bit [127:0] p_occupied,p_reserved,p_confirmed;
  logic [63:0] p_identities[$];
  int unsigned p_codes[$],p_status;

  function new(string name="i3c_setaasa_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_setaasa_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_targets=src.p_targets;
    p_expected_pids=src.p_expected_pids;
    p_occupied=src.p_occupied;
    p_reserved=src.p_reserved;
    p_confirmed=src.p_confirmed;
    p_identities=src.p_identities;
    p_codes=src.p_codes;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_setaasa_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_targets===other.p_targets && p_expected_pids===other.p_expected_pids &&
           p_occupied===other.p_occupied && p_reserved===other.p_reserved &&
           p_confirmed===other.p_confirmed && p_identities===other.p_identities &&
           p_codes===other.p_codes && p_status===other.p_status &&
           super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.assign_static_addresses(p_targets,p_expected_pids,p_occupied,p_reserved,p_confirmed,
                                p_identities,p_codes,p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_setaasa_cmd) i3c_setaasa_seq;

class i3c_sdr_train_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_sdr_train_cmd)
  bit [6:0] p_targets[$]; // input
  bit p_reads[$]; // input
  int unsigned p_lengths[$]; // input
  longint unsigned p_offsets[$]; // input
  int unsigned p_pointer_bytes[$]; // input
  bit p_lsb_first[$]; // input
  logic [7:0] p_outgoing[$]; // input
  bit [127:0] p_allowed; // input
  bit [127:0] p_with_data; // input
  bit p_allow_join; // input
  int unsigned p_max_bytes; // input
  int unsigned p_attempts; // input
  int unsigned p_budget; // input
  bit p_continue_on_target_nack;
  logic [7:0] p_incoming[$]; // output
  logic [7:0] p_event_headers[$]; // output
  logic [7:0] p_event_bytes[$]; // output
  int unsigned p_event_lengths[$]; // output
  int unsigned p_event_codes[$]; // output
  int unsigned p_loss_bits[$]; // output
  int unsigned p_event_owners[$]; // output
  int unsigned p_counts[$]; // output
  int unsigned p_pointers[$]; // output
  int unsigned p_codes[$]; // output
  int unsigned p_elapsed_ticks[$]; // output
  int unsigned p_completed; // output
  int unsigned p_status; // output
  function new(string name="i3c_sdr_train_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_sdr_train_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_targets=src.p_targets;
    p_reads=src.p_reads;
    p_lengths=src.p_lengths;
    p_offsets=src.p_offsets;
    p_pointer_bytes=src.p_pointer_bytes;
    p_lsb_first=src.p_lsb_first;
    p_outgoing=src.p_outgoing;
    p_allowed=src.p_allowed;
    p_with_data=src.p_with_data;
    p_allow_join=src.p_allow_join;
    p_max_bytes=src.p_max_bytes;
    p_attempts=src.p_attempts;
    p_budget=src.p_budget;
    p_continue_on_target_nack=src.p_continue_on_target_nack;
    p_incoming=src.p_incoming;
    p_event_headers=src.p_event_headers;
    p_event_bytes=src.p_event_bytes;
    p_event_lengths=src.p_event_lengths;
    p_event_codes=src.p_event_codes;
    p_loss_bits=src.p_loss_bits;
    p_event_owners=src.p_event_owners;
    p_counts=src.p_counts;
    p_pointers=src.p_pointers;
    p_codes=src.p_codes;
    p_elapsed_ticks=src.p_elapsed_ticks;
    p_completed=src.p_completed;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_sdr_train_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_targets!==other.p_targets) return 0;
    if(p_reads!==other.p_reads) return 0;
    if(p_lengths!==other.p_lengths) return 0;
    if(p_offsets!==other.p_offsets) return 0;
    if(p_pointer_bytes!==other.p_pointer_bytes) return 0;
    if(p_lsb_first!==other.p_lsb_first) return 0;
    if(p_outgoing!==other.p_outgoing) return 0;
    if(p_allowed!==other.p_allowed) return 0;
    if(p_with_data!==other.p_with_data) return 0;
    if(p_allow_join!==other.p_allow_join) return 0;
    if(p_max_bytes!==other.p_max_bytes) return 0;
    if(p_attempts!==other.p_attempts) return 0;
    if(p_budget!==other.p_budget || p_continue_on_target_nack!==other.p_continue_on_target_nack) return 0;
    if(p_incoming!==other.p_incoming) return 0;
    if(p_event_headers!==other.p_event_headers) return 0;
    if(p_event_bytes!==other.p_event_bytes) return 0;
    if(p_event_lengths!==other.p_event_lengths) return 0;
    if(p_event_codes!==other.p_event_codes) return 0;
    if(p_loss_bits!==other.p_loss_bits) return 0;
    if(p_event_owners!==other.p_event_owners) return 0;
    if(p_counts!==other.p_counts) return 0;
    if(p_pointers!==other.p_pointers) return 0;
    if(p_codes!==other.p_codes) return 0;
    if(p_elapsed_ticks!==other.p_elapsed_ticks) return 0;
    if(p_completed!==other.p_completed) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.sdr_train(p_targets,
      p_reads,
      p_lengths,
      p_offsets,
      p_pointer_bytes,
      p_lsb_first,
      p_outgoing,
      p_allowed,
      p_with_data,
      p_allow_join,
      p_max_bytes,
      p_attempts,
      p_budget,
      p_incoming,
      p_event_headers,
      p_event_bytes,
      p_event_lengths,
      p_event_codes,
      p_loss_bits,
      p_event_owners,
      p_counts,
      p_pointers,
      p_codes,
      p_elapsed_ticks,
      p_completed,
      p_status,p_continue_on_target_nack);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_sdr_train_cmd) i3c_sdr_train_seq;

class i3c_set_events_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_set_events_cmd)
  bit p_enable_events; // input
  bit [6:0] p_targets[$]; // input
  byte unsigned p_masks[$]; // input
  int unsigned p_budget; // input
  int unsigned p_completed; // output
  int unsigned p_status; // output
  logic [7:0] p_observed_header; // output
  function new(string name="i3c_set_events_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_set_events_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_enable_events=src.p_enable_events;
    p_targets=src.p_targets;
    p_masks=src.p_masks;
    p_budget=src.p_budget;
    p_completed=src.p_completed;
    p_status=src.p_status;
    p_observed_header=src.p_observed_header;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_set_events_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_enable_events!==other.p_enable_events) return 0;
    if(p_targets!==other.p_targets) return 0;
    if(p_masks!==other.p_masks) return 0;
    if(p_budget!==other.p_budget) return 0;
    if(p_completed!==other.p_completed) return 0;
    if(p_status!==other.p_status) return 0;
    if(p_observed_header!==other.p_observed_header) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.set_events(p_enable_events,
      p_targets,
      p_masks,
      p_budget,
      p_completed,
      p_status,
      p_observed_header);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_set_events_cmd) i3c_set_events_seq;


class i3c_target_reset_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_target_reset_cmd)
  bit p_use_broadcast;
  byte unsigned p_broadcast_action;
  bit [6:0] p_targets[$];
  byte unsigned p_actions[$];
  time p_hold_time=40ns;
  int unsigned p_status;
  function new(string name="i3c_target_reset_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_target_reset_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_use_broadcast=src.p_use_broadcast;
    p_broadcast_action=src.p_broadcast_action;
    p_targets=src.p_targets;
    p_actions=src.p_actions;
    p_hold_time=src.p_hold_time;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_target_reset_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_use_broadcast==other.p_use_broadcast && p_broadcast_action==other.p_broadcast_action &&
           p_targets===other.p_targets && p_actions===other.p_actions &&
           p_hold_time===other.p_hold_time && p_status===other.p_status &&
           super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    bus.target_reset(p_use_broadcast,p_broadcast_action,p_targets,p_actions,p_hold_time,p_status);
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_target_reset_cmd) i3c_target_reset_seq;


class i3c_group_address_cmd extends i3c_service_item;
  `uvm_object_utils(i3c_group_address_cmd)
  bit p_reset;
  bit p_broadcast;
  bit [6:0] p_address;
  bit [6:0] p_targets[$];
  bit [127:0] p_occupied;
  int unsigned p_completed;
  int unsigned p_status;
  function new(string name="i3c_group_address_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    i3c_group_address_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_reset=src.p_reset;
    p_broadcast=src.p_broadcast;
    p_address=src.p_address;
    p_targets=src.p_targets;
    p_occupied=src.p_occupied;
    p_completed=src.p_completed;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    i3c_group_address_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    return p_reset==other.p_reset && p_broadcast==other.p_broadcast &&
           p_address==other.p_address && p_targets===other.p_targets &&
           p_occupied==other.p_occupied && p_completed===other.p_completed &&
           p_status===other.p_status && super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual i3c_if bus);
    p_completed=0;
    if(p_reset) bus.reset_group_addresses(p_broadcast,p_address,p_status);
    else if(!p_broadcast)
      bus.assign_group_address(p_address,p_targets,p_occupied,p_completed,p_status);
    else p_status=1;
    status=p_status;
  endtask
endclass
typedef i3c_service_seq #(i3c_group_address_cmd) i3c_group_address_seq;
