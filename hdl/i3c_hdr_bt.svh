// SPDX-License-Identifier: Apache-2.0
package i3c_hdr_bt_pkg;
  timeunit 1ns; timeprecision 1ps;
  import i3c_topology_pkg::*;

  localparam int unsigned BT_MAX_BLOCK_DELAY_BYTES=1024;

  typedef logic [7:0] bt_byte_t;
  typedef bt_byte_t bt_bytes_t[$];
  typedef int unsigned bt_block_delays_t[$];
  typedef bt_bytes_t bt_ccc_payloads_t[$];
  typedef struct packed {
    logic [3:0] value;
    bit [3:0] drive;
  } bt_edge_t;
  typedef bt_edge_t bt_edges_t[$];
  typedef logic [3:0] bt_samples_t[$];

  typedef struct packed {
    address_t address;
    bit read_en,crc32,target_clock,ccc_continue,disallow_delay;
    logic [31:0] command;  // Cmd0 in bits 7:0.
  } bt_header_t;

  typedef enum {BT_OK,BT_BAD_ARGUMENT,BT_TRUNCATED,BT_FRAMING,
                BT_HEADER_PARITY,BT_NACK,BT_BAD_CRC,BT_CRC_UNVERIFIED,
                BT_TIMEOUT,BT_RESET,BT_TERMINATED,BT_BUS_BUSY,BT_CAPABILITY,BT_READ_LIMIT,BT_CLOCK_TIMEOUT} bt_status_t;
  typedef enum {BT_DATA_BYTE,BT_TRANSITION_BYTE,BT_DATA_CONTROL} bt_byte_kind_t;
  typedef struct {
    bt_header_t header;
    octet_t format;
    bt_bytes_t write_bytes;
    int unsigned max_read_bytes,max_delay_bytes;
  } bt_message_t;
  typedef bt_message_t bt_messages_t[$];
  typedef struct {
    address_t address;
    octet_t format;
    logic [15:0] max_write_length;
  } bt_ccc_endpoint_t;
  typedef bt_ccc_endpoint_t bt_ccc_endpoints_t[$];

  function automatic bit bt_supports_ccc(input octet_t opcode);
    return opcode inside {[8'h00:8'h05], [8'h80:8'h85], DEFTGTS, DEFGRPA, SETBUSCON, [8'h09:8'h0a], [8'h89:8'h8c],
                          SETXTIME_BCAST,SETXTIME_DIRECT,GETXTIME,8'h2c,8'h9b,8'h9c,8'h8e,8'h8f,
                          GETSTATUS,GETMXDS,GETCAPS,SETBRGTGT,SETROUTE,MLANE_BCAST,MLANE_DIRECT,RSTACT_DIRECT};
  endfunction

  function automatic bit bt_has_context_length(input int unsigned wire_count,context_data_count,
                                               input logic [7:0] final_byte);
    int unsigned logical_count;
    if(context_data_count>=wire_count) return 0;
    logical_count=context_data_count+1;
    if(logical_count%2) return wire_count==logical_count+1 && final_byte===0;
    return wire_count==logical_count;
  endfunction

  function automatic bit bt_ccc_is_topology(input logic [7:0] opcode);
    return opcode===DEFTGTS || opcode===DEFGRPA;
  endfunction

  function automatic bit bt_ccc_has_endpoint_table(input logic [7:0] opcode);
    return opcode===SETBRGTGT || opcode===SETROUTE;
  endfunction

  function automatic int bt_endpoint_table_length(const ref bt_bytes_t bytes_q,input bit on_wire);
    int logical_length;
    if(!bytes_q.size() || $isunknown(bytes_q[0])) return -1;
    logical_length=1+3*int'(bytes_q[0]);
    if(bytes_q.size()!=logical_length+(on_wire && logical_length%2!=0)) return -1;
    if(on_wire && logical_length%2 && bytes_q[logical_length]!==0) return -1;
    return logical_length;
  endfunction

  // The topology count defines the useful bytes, even when the last pair is padded.
  function automatic int bt_topology_length(input logic [7:0] opcode,
      const ref bt_bytes_t bytes_q,input bit on_wire);
    int count,logical_length;
    if(opcode===DEFTGTS) begin
      if(!bytes_q.size() || $isunknown(bytes_q[0]) || bytes_q[0]<2) return -1;
      count=int'(bytes_q[0]);
      logical_length=1+4*count;
    end else begin
      if(bytes_q.size()<3 || $isunknown(bytes_q[2])) return -1;
      count=int'(bytes_q[2]);
      logical_length=3+count;
    end
    if(bytes_q.size()!=logical_length+(on_wire && (logical_length%2)!=0)) return -1;
    if(on_wire && logical_length%2 && bytes_q[logical_length]!==0) return -1;
    foreach(bytes_q[i]) if($isunknown(bytes_q[i])) return -1;
    return logical_length;
  endfunction

  function automatic bit bt_ccc_has_event_mask(input logic [7:0] opcode);
    return opcode inside {8'h00,8'h01,8'h80,8'h81};
  endfunction

  function automatic bit bt_ccc_has_read_limit(input logic [7:0] opcode);
    return opcode inside {8'h0a,8'h8a,8'h8c};
  endfunction

  function automatic bit bt_ccc_is_read(input logic [7:0] opcode);
    return opcode inside {8'h8b,8'h8c,8'h8e,8'h8f,GETSTATUS,GETMXDS,GETCAPS,
                          MLANE_DIRECT,RSTACT_DIRECT,GETXTIME};
  endfunction

  function automatic bit bt_query_selector_supported(input logic [7:0] opcode,selector);
    if(opcode===RSTACT_DIRECT)
      return !$isunknown(selector) && selector inside {8'h00,8'h01,8'h02,8'h81,8'h82};
    if(opcode===MLANE_BCAST) return mlane_set_length(selector,0)>=0;
    if(opcode===MLANE_DIRECT) return mlane_get_selector(selector) || selector===ML_RESET;
    return selector===0 ||
           ((selector===TESTPAT || selector===VTCAPS) && opcode===GETCAPS) ||
           (selector===ROLE_SELECTOR && opcode inside {GETSTATUS,GETMXDS,GETCAPS});
  endfunction

  function automatic int bt_mlane_set_payload_length(input logic [7:0] selector,
      const ref bt_bytes_t payload,input bit group_address);
    int length;
    length=mlane_set_length(selector,group_address);
    if(length<0 || payload.size()!=2*length) return -1;
    if(length && (!valid_hdr_bt_format(payload[0]) || payload[1]!==8'h00)) return -1;
    return length;
  endfunction

  function automatic int unsigned bt_ccc_wire_budget(input logic [7:0] opcode,selector);
    case(opcode)
      MLANE_DIRECT: begin
        case(selector)
          ML_FORMATS: return 256;
          ML_GROUP_REPORT: return 766;
          default: return 2;
        endcase
      end
      8'h8c,GETXTIME: return 4;
      8'h8d: return 6;
      GETMXDS: return selector===ROLE_SELECTOR?2:6;
      GETCAPS: return (selector inside {ROLE_SELECTOR,VTCAPS})?2:4;
      default: return 2;
    endcase
  endfunction

  // A CCC's semantics resolve meaningful bytes within the final wire pair.
  function automatic int bt_ccc_logical_length(input logic [7:0] opcode,input int wire_count,
                                             input logic [7:0] selector=0);
    if(bt_ccc_has_event_mask(opcode) || opcode===8'h9b) return wire_count==2?1:-1;
    if(bt_ccc_has_read_limit(opcode))
      return wire_count==4?3:(wire_count==2?2:-1);
    case(opcode)
      MLANE_DIRECT: begin
        if(wire_count<2 || wire_count%2 || wire_count>bt_ccc_wire_budget(opcode,selector)) return -1;
        case(selector)
          ML_HDR_BT,ML_GROUP_CAPS: return wire_count==2?1:-1;
          ML_FORMATS: return wire_count;
          ML_GROUP_REPORT: begin
            if(wire_count%3==1) return wire_count;
            if(wire_count%3==2) return wire_count-1;
            return -1;
          end
          default: return -1;
        endcase
      end
      8'h8d: return wire_count==6?6:-1;
      8'h8e,8'h8f,RSTACT_DIRECT: return wire_count==2?1:-1;
      GETSTATUS,8'h8b: return wire_count==2?2:-1;
      GETXTIME: return wire_count==4?4:-1;
      GETMXDS: begin
        if(selector===ROLE_SELECTOR) return wire_count==2?1:-1;
        return wire_count==6?5:(wire_count==2?2:-1);
      end
      GETCAPS: begin
        if(selector===TESTPAT) return wire_count==4?4:-1;
        if(selector inside {ROLE_SELECTOR,VTCAPS}) return wire_count==2?2:-1;
        return (wire_count inside {2,4})?wire_count:-1;
      end
      default: return wire_count;
    endcase
  endfunction

  typedef struct {
    bt_status_t status;
    bt_bytes_t read_bytes;
    int unsigned transferred;
  } bt_message_result_t;
  typedef bt_message_result_t bt_message_results_t[$];

  function automatic int unsigned bt_data_lanes(input octet_t format);
    return int'(format[2:0])+1;
  endfunction

  function automatic int unsigned bt_header_lanes(input octet_t format);
    return bt_data_lanes(common_hdr_bt_format(format));
  endfunction

  function automatic int bt_bit_index(input int lanes,position,input bt_byte_kind_t kind);
    if(kind==BT_DATA_BYTE) return position;
    if(lanes==2) begin
      case(position)
        1: return 2;
        2: return 1;
        4: return kind==BT_DATA_CONTROL?5:4;
        5: return kind==BT_DATA_CONTROL?4:5;
        default: return position;
      endcase
    end
    if(lanes==4) begin
      if(position==1) return 4;
      if(position==4) return 1;
    end
    return position;
  endfunction

  function automatic void bt_pack_byte(input bt_byte_t value,input int lanes,
      input bt_byte_kind_t kind,input bit release_after_park,ref bt_edges_t edges);
    for(int edge_index=0;edge_index<8/lanes;edge_index++) begin
      bt_edge_t item;
      item='0;
      for(int lane=0;lane<lanes;lane++) begin
        int index;
        index=bt_bit_index(lanes,edge_index*lanes+lane,kind);
        item.value[lane]=value[index];
        item.drive[lane]=kind==BT_DATA_BYTE || (index!=1 &&
            !(release_after_park && edge_index!=0 && (lane!=0 || edge_index>=2)));
      end
      edges.push_back(item);
    end
  endfunction

  function automatic bit bt_take_byte(const ref bt_samples_t samples,ref int cursor,
      input int lanes,input bt_byte_kind_t kind,output bt_byte_t value);
    value='x;
    if(cursor<0 || samples.size()-cursor<8/lanes) return 0;
    for(int edge_index=0;edge_index<8/lanes;edge_index++) begin
      for(int lane=0;lane<lanes;lane++)
        value[bt_bit_index(lanes,edge_index*lanes+lane,kind)]=samples[cursor][lane];
      cursor++;
    end
    return 1;
  endfunction

  function automatic logic [1:0] bt_header_parity(input logic [47:0] header_prefix);
    logic [1:0] parity;
    parity=2'b01;
    for(int i=0;i<46;i++) parity[i%2]^=header_prefix[i];
    return parity;
  endfunction

  function automatic bit bt_valid_header(input bt_header_t header,input bit group_address);
    return !$isunknown(header.command) &&
           (valid_dynamic(header.address) || header.address==7'h7e) &&
           (!group_address || (!header.read_en && valid_dynamic(header.address))) &&
           (header.read_en || !(header.target_clock || header.disallow_delay));
  endfunction

  function automatic bt_status_t bt_encode_header(input bt_header_t header,input octet_t format,
      input bit group_address,output bt_edges_t edges);
    logic [47:0] prefix;
    bt_byte_t transition;
    int lanes;
    edges.delete();
    if(!valid_hdr_bt_format(format) || !bt_valid_header(header,group_address)) return BT_BAD_ARGUMENT;
    lanes=bt_header_lanes(format);
    prefix[7:0]={header.address,header.read_en};
    prefix[39:8]=header.command;
    prefix[47:40]={2'b0,1'b0,1'b1,header.ccc_continue,header.target_clock,header.crc32,header.read_en};
    prefix[47:46]=bt_header_parity(prefix);
    for(int i=0;i<6;i++) bt_pack_byte(prefix[8*i+:8],lanes,BT_DATA_BYTE,0,edges);
    transition={3'b111,2'b00,header.disallow_delay,2'b11};
    bt_pack_byte(transition,lanes,BT_TRANSITION_BYTE,0,edges);
    return BT_OK;
  endfunction

  function automatic bt_status_t bt_decode_header(const ref bt_samples_t samples,ref int cursor,
      input octet_t format,input bit group_address,output bt_header_t header);
    logic [47:0] prefix;
    bt_byte_t transition,required_high;
    int lanes;
    header='0;
    if(!valid_hdr_bt_format(format)) return BT_BAD_ARGUMENT;
    lanes=bt_header_lanes(format);
    for(int i=0;i<6;i++)
      if(!bt_take_byte(samples,cursor,lanes,BT_DATA_BYTE,prefix[8*i+:8])) return BT_TRUNCATED;
    if(!bt_take_byte(samples,cursor,lanes,BT_TRANSITION_BYTE,transition)) return BT_TRUNCATED;
    if($isunknown(prefix) || $isunknown(transition[4:0])) return BT_FRAMING;
    if(prefix[47:46]!==bt_header_parity(prefix)) return BT_HEADER_PARITY;
    header.address=prefix[7:1];
    header.read_en=prefix[0];
    header.command=prefix[39:8];
    header.crc32=prefix[41]; header.target_clock=prefix[42];
    header.ccc_continue=prefix[43]; header.disallow_delay=transition[2];
    required_high=lanes==1?8'h80:(lanes==2?8'hc0:8'he0);
    if(!bt_valid_header(header,group_address) || prefix[40]!=prefix[0] ||
       prefix[45:44]!=2'b01 || transition[4:3]!=0 || !transition[0] ||
       (transition & required_high)!==required_high) return BT_FRAMING;
    return transition[1]?BT_NACK:BT_OK;
  endfunction

  function automatic logic [31:0] bt_crc_seed(input bit crc32);
    return crc32?32'hffffffff:32'h0000ffff;
  endfunction

  function automatic logic [31:0] bt_crc_byte(input bit crc32,
      input logic [31:0] previous,input bt_byte_t value);
    logic [31:0] result,polynomial;
    polynomial=crc32?32'hedb88320:32'h0000a001;
    result=previous;
    for(int i=0;i<8;i++) begin
      logic feedback;
      feedback=result[0]^value[i];
      result=(result>>1)^({32{feedback}} & polynomial);
    end
    return result;
  endfunction

  function automatic bt_byte_t bt_data_control(input bit last,delay_byte,input int bytes_valid);
    bt_byte_t control;
    control={4'b0,1'b0,last,2'b11};
    if(last) control[7:4]=4'(bytes_valid/2-1);
    else control[4]=delay_byte;
    control[3]=~^control[7:2];
    return control;
  endfunction

  function automatic bt_byte_t bt_crc_control(input bit crc32,terminated);
    bt_byte_t control;
    control={1'b0,terminated,crc32,5'b0};
    control[3]=~^control[7:2];
    return control;
  endfunction

  function automatic bt_status_t bt_encode_payload(input bt_header_t header,input octet_t format,
      const ref bt_bytes_t payload,output bt_edges_t edges);
    logic [31:0] crc;
    int lanes;
    edges.delete();
    if(!valid_hdr_bt_format(format) || payload.size()%2) return BT_BAD_ARGUMENT;
    foreach(payload[i]) if($isunknown(payload[i])) return BT_BAD_ARGUMENT;
    if(!payload.size()) return BT_OK;
    lanes=bt_data_lanes(format);
    crc=bt_crc_seed(header.crc32);
    for(int offset=0;offset<payload.size();offset+=32) begin
      int count;
      bt_byte_t control;
      count=payload.size()-offset;
      if(count>32) count=32;
      control=bt_data_control(offset+count==payload.size(),0,count);
      bt_pack_byte(control,lanes,BT_DATA_CONTROL,0,edges);
      crc=bt_crc_byte(header.crc32,crc,control);
      for(int i=0;i<32;i++) begin
        bt_byte_t value;
        value=i<count?payload[offset+i]:0;
        bt_pack_byte(value,lanes,BT_DATA_BYTE,0,edges);
        if(i<count) crc=bt_crc_byte(header.crc32,crc,value);
      end
    end
    bt_pack_byte(bt_crc_control(header.crc32,0),lanes,BT_DATA_BYTE,0,edges);
    for(int i=0;i<4;i++) bt_pack_byte(crc[8*i+:8],lanes,BT_DATA_BYTE,0,edges);
    bt_pack_byte(8'h03,lanes,BT_TRANSITION_BYTE,header.read_en,edges);
    return BT_OK;
  endfunction

  function automatic bt_status_t bt_decode_payload(input bt_header_t header,input octet_t format,
      const ref bt_samples_t samples,output bt_bytes_t payload,output bit terminated,
      output int unsigned delay_bytes);
    bt_bytes_t incoming;
    logic [31:0] crc,received;
    int lanes,cursor;
    int unsigned consecutive_delays;
    bit last_block;
    bt_byte_t control,verify_byte;
    payload.delete(); terminated=0; delay_bytes=0;
    if(!valid_hdr_bt_format(format)) return BT_BAD_ARGUMENT;
    if(!samples.size()) return BT_OK;
    lanes=bt_data_lanes(format); cursor=0; consecutive_delays=0;
    crc=bt_crc_seed(header.crc32);
    while(!last_block && !terminated) begin
      int count;
      if(!bt_take_byte(samples,cursor,lanes,BT_DATA_CONTROL,control)) return BT_TRUNCATED;
      if($isunknown(control) || !control[0]) return BT_FRAMING;
      terminated=!control[1];
      // A receiver taking over SDA[0] can override later parity-bearing bits.
      if(!terminated && (^control[7:2])!==1) return BT_FRAMING;
      if(terminated) begin
        if(lanes<4 && control[bt_bit_index(lanes,2*lanes,BT_DATA_CONTROL)]!==1'b0)
          return BT_FRAMING;
        crc=bt_crc_byte(header.crc32,crc,control);
        break;
      end
      last_block=control[2];
      if(!last_block) begin
        if(control[7:5]!=0) return BT_FRAMING;
        if(control[4]) begin
          if(!header.read_en || header.disallow_delay) return BT_FRAMING;
          delay_bytes++;
          consecutive_delays++;
          if(consecutive_delays>BT_MAX_BLOCK_DELAY_BYTES) return BT_FRAMING;
          continue;
        end
      end
      consecutive_delays=0;
      crc=bt_crc_byte(header.crc32,crc,control);
      count=last_block?2*(int'(control[7:4])+1):32;
      for(int i=0;i<32;i++) begin
        bt_byte_t value;
        if(!bt_take_byte(samples,cursor,lanes,BT_DATA_BYTE,value)) return BT_TRUNCATED;
        if(i<count) begin
          if($isunknown(value)) return BT_FRAMING;
          incoming.push_back(value);
          crc=bt_crc_byte(header.crc32,crc,value);
        end
      end
    end
    if(!bt_take_byte(samples,cursor,lanes,BT_DATA_BYTE,control)) return BT_TRUNCATED;
    if(control!==bt_crc_control(header.crc32,terminated)) return BT_FRAMING;
    for(int i=0;i<4;i++)
      if(!bt_take_byte(samples,cursor,lanes,BT_DATA_BYTE,received[8*i+:8])) return BT_TRUNCATED;
    if(!bt_take_byte(samples,cursor,lanes,BT_TRANSITION_BYTE,verify_byte)) return BT_TRUNCATED;
    if(cursor!=samples.size() || $isunknown(verify_byte[4:0]) ||
       verify_byte[4:2]!=0 || !verify_byte[0]) return BT_FRAMING;
    if(received!==crc) return BT_BAD_CRC;
    payload=incoming;
    return verify_byte[1]?BT_CRC_UNVERIFIED:BT_OK;
  endfunction
endpackage
