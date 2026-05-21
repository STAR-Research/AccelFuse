// Author: Cornell University
//
// Module Name :    rpc
// Project :        F-NIC
// Description :    RPC processing unit

`include "cpu_if_defs.vh"
`include "nic_defs.vh"

`include "connection_manager.sv"
// `define COMPRESS

module rpc
    #(
        parameter NIC_ID = 0
    )
    (
    input logic clk,
    input logic reset,

    // Control
    input logic initialize,

    input logic conn_setup_en_in,
    input ConnSetupFrame conn_setup_frame_in,
    output ConnSetupStatus conn_setup_status_out,

    // Inputs to/from CPU
    input logic   rpc_valid_in,
    input RpcIf   rpc_in,

    output logic  rpc_valid_out,
    output RpcIf  rpc_out,

    // Ports to/from network
    output NetworkIf network_tx_out,
    input NetworkIf network_rx_in,

    output logic rpc_ready,
    input logic rpc_timer,

    // Status
    output logic initialized,
    output logic error
    );


    // =============================================================
    // RPC connection manager
    // =============================================================
    ConnectionControlIf c_ctl_if;
    logic conn_setup_parsing_error;
    logic [4:0] setup_vector;

    // Parse input from ConnSetupFrame to ConnectionControlIf
    integer i;
    always_ff @(posedge clk) begin
        if (reset) begin
            conn_setup_parsing_error <= 1'b0;
            c_ctl_if.enable <= 1'b0;

            for(i=0;i<4;i=i+1) begin
                setup_vector[i] <= 1'b0;
            end

        end else begin
            c_ctl_if.enable <= 1'b0;

            if (conn_setup_en_in) begin
                case (conn_setup_frame_in.cmd)
                    setUpConnId: begin
                        c_ctl_if.conn_id <= conn_setup_frame_in.data;
                        setup_vector[0] <= 1'b1;
                    end

                    setUpOpen: begin
                        c_ctl_if.open <= conn_setup_frame_in.data;
                        setup_vector[1] <= 1'b1;
                    end

                    setUpDestIPv4: begin
                        c_ctl_if.dest_ip <= conn_setup_frame_in.data;
                        setup_vector[2] <= 1'b1;
                    end

                    setUpDestPort: begin
                        c_ctl_if.dest_port <= conn_setup_frame_in.data;
                        setup_vector[3] <= 1'b1;
                    end

                    setUpClientFlowId: begin
                        c_ctl_if.client_flow_id <= conn_setup_frame_in.data;
                        setup_vector[4] <= 1'b1;
                    end

                    setUpEnable: begin
                        if (c_ctl_if.open) begin
                            if (~(setup_vector[0] &&
                                  setup_vector[1] &&
                                  setup_vector[2] &&
                                  setup_vector[3] &&
                                  setup_vector[4])) begin
                                $display("NIC%d::RPC failed to open connection, not all the parameters are set ", NIC_ID);
                                conn_setup_parsing_error <= 1'b1;

                            end else begin
                                $display("NIC%d::RPC setting up connection: <%p>", NIC_ID, c_ctl_if);
                                c_ctl_if.enable <= 1'b1;

                                for(i=0;i<4;i=i+1) begin
                                    setup_vector[i] <= 1'b0;
                                end
                            end
                        end else begin
                            if (~setup_vector[0]) begin
                                $display("NIC%d::RPC failed to close connection, not all the parameters are set ", NIC_ID);
                                conn_setup_parsing_error <= 1'b1;

                            end else begin
                                $display("NIC%d::RPC setting up connection: <%p>", NIC_ID, c_ctl_if);
                                c_ctl_if.enable <= 1'b1;

                                for(i=0;i<4;i=i+1) begin
                                    setup_vector[i] <= 1'b0;
                                end
                            end
                        end
                    end

                    default: begin
                        $display("NIC%d::RPC failed to set up connection, wrong command: ", NIC_ID, conn_setup_frame_in.cmd);
                        conn_setup_parsing_error <= 1'b1;
                    end
                endcase
            end
        end
    end

    // Connection manager
    logic ct_error;
    CManagerNetRpcIf ct_net_out;
    CManagerNetRpcIf ct_net_in;
    CManagerRpcIf cm_rpc_out;

    assign rpc_out.flow_id = cm_rpc_out.flow_id;
    assign rpc_out.rpc_data = cm_rpc_out.rpc_data;
    assign rpc_valid_out = cm_rpc_out.valid;

    connection_manager #(
            .NIC_ID(NIC_ID),
            .LCACHE_SIZE(LCONN_TBL_SIZE)
        ) c_manager (
            .clk(clk),
            .reset(reset),

            .initialize(initialize),

            .c_ctl_in(c_ctl_if),
            .c_ctl_status_out(conn_setup_status_out),

            .rpc_in('{rpc_data: rpc_in.rpc_data,
                      flow_id: rpc_in.flow_id,
                      valid: rpc_valid_in}),
            .rpc_net_out(ct_net_out),

            .rpc_net_in(ct_net_in),
            .rpc_out(cm_rpc_out),

            .initialized(initialized),
            .error(ct_error)
        );


logic [63:0] device_exception_bus;
logic kernel_irqs;
// AVM avm_mem_gmem0_0_port_0_0_rw
logic avm_mem_gmem0_0_port_0_0_rw_enable;
logic avm_mem_gmem0_0_port_0_0_rw_read;
logic avm_mem_gmem0_0_port_0_0_rw_write;
logic [40:0] avm_mem_gmem0_0_port_0_0_rw_address;
logic [63:0] avm_mem_gmem0_0_port_0_0_rw_writedata;
logic [7:0] avm_mem_gmem0_0_port_0_0_rw_byteenable;
logic [63:0] avm_mem_gmem0_0_port_0_0_rw_readdata;
logic avm_mem_gmem0_0_port_0_0_rw_readdatavalid;
logic avm_mem_gmem0_0_port_0_0_rw_writeack;
// AVST avm_channel_id_acl_c_InPipeId_pipe_channel_read
logic avm_channel_id_acl_c_InPipeId_pipe_channel_read_valid;
logic avm_channel_id_acl_c_InPipeId_pipe_channel_read_ready;
logic [7:0] avm_channel_id_acl_c_InPipeId_pipe_channel_read_data;
// AVST avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write
logic avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid;
logic avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready;
logic [15:0] avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_data;
// AVS csr_ring_root_avs
logic csr_ring_root_avs_enable;
logic csr_ring_root_avs_read;
logic csr_ring_root_avs_write;
logic [4:0] csr_ring_root_avs_address;
logic [63:0] csr_ring_root_avs_writedata;
logic [7:0] csr_ring_root_avs_byteenable;
logic csr_ring_root_avs_waitrequest;
logic [63:0] csr_ring_root_avs_readdata;
logic csr_ring_root_avs_readdatavalid;

logic [63:0] huffToLz77Data;
logic huffToLzReady;
logic huffToLzValid;


logic [47:0] lzToByteStack;
logic lzToByteReady;
logic lzToByteValid;


logic [48:0] outpipe;
logic outpipeReady;
logic outpipeValid;

    // =============================================================
    // Serializers
    // =============================================================
    // Serialization
    always_ff @(posedge clk) begin
        // Init vals
        network_tx_out <= {($bits(NetworkIf)){1'b0}};

        // Serialize rpc to network
        if (ct_net_out.valid) begin
            $display("NIC%d::RPC serializing rpc data %p", NIC_ID, ct_net_out.rpc_data);

            network_tx_out.addr_tpl <= ct_net_out.net_addr;

            // **********************************
            //
            // More complex RPC data transformation should be placed here:
            // - compression
            // - encryption
            // - etc.
            //
            // **********************************
            network_tx_out.payload[$bits(RpcPckt)-1:0] <= ct_net_out.rpc_data;
            network_tx_out.payload[$bits(RpcPckt)-1:$bits(RpcPckt)-33] <= rpc_timer;
            network_tx_out.payload[31:0] <= rpc_timer;
            network_tx_out.valid <= 1'b1;
        end

        if (reset) begin
            network_tx_out.valid <= 1'b0;
        end
    end

    typedef enum {  Ingress,
                    SetupInput,
                    StartKernels,
                    InputOutput,
                    Egress,
                    Reset,
                    CheckFinish,    
                    WriteFinish} ProcessingStates;


    ProcessingStates processingStage;
    //RpcPckt data_1;
    logic [15:0] processedBytes;
    logic [415:0] argv;
    RpcHeader hdr;
    logic [415:0] decompArgv;
    logic hasWritten;
    logic [31:0] stuckTime;
    logic [2:0] debug;

    logic flag;
    assign flag = outpipe[40];
    logic [7:0] numbytes;
    assign numbytes = outpipe[39:32];
    logic [10:0] numBytesBits;
    assign numBytesBits = numbytes << 3;
    logic [31:0] data;
    assign data = outpipe[31:0];

    
    // Deserialization
    always_ff @(posedge clk) begin
        // Init vals
        ct_net_in <= {($bits(CManagerNetRpcIf)){1'b0}};

        if (network_rx_in.valid & processingStage == Ingress) begin
            // deserialize as request
            $display("NIC%d::RPC DeSerializing rpc %p", NIC_ID, network_rx_in.payload[$bits(RpcPckt)-1:0]);

            ct_net_in.net_addr <= network_rx_in.addr_tpl;
            {argv, hdr} <= network_rx_in.payload[$bits(RpcPckt)-1:0];
            // **********************************
            // 
            // More complex RPC datatransformation should be placed here:
            // - compression
            // - encryption
            // - etc.
            //
            // **********************************
            ct_net_in.rpc_data <= network_rx_in.payload[$bits(RpcPckt)-1:0];
            ct_net_in.valid   <= 1'b1;
            processedBytes <= 16'd0;
            `ifdef COMPRESS
                processingStage <= SetupInput;
            `else
                processingStage <= Ingress;
            `endif
            stuckTime <= 'd0;
            // csr_ring_root_avs_read <= 1'b1;
            // backpressure
        end else if (processingStage == SetupInput) begin
            debug <= argv[2:0];
            gzip_writedata <= {16'b0, 16'b0, 16'b0, hdr.argl};
            gzip_address <= 5'b10000;
            gzip_write <= 1'b1;

            processedBytes <= 16'd10;
            argv <= argv << 80;
            // processingStage <= gzip_wait | !gzip_write ? SetupInput : StartKernels ;
            processingStage <= StartKernels;
        end else if (processingStage == StartKernels) begin
            gzip_writedata <= 'hFFFFFFFF;
            gzip_address <= 5'b00001;
            gzip_write <= 1'b1;
            processingStage <= gzip_wait ? StartKernels : InputOutput ;
        end else if (processingStage == InputOutput) begin
            csr_ring_root_avs_read <= 1'b0;
            gzip_write <= 1'b0;

            // if (stuckTime[7:0] == 8'hff) begin
            //     csr_ring_root_avs_read <= 1'b1;
            //     gzip_address <= 5'b0;
            // end else if (stuckTime[8] == 1'b0 && csr_ring_root_avs_readdatavalid) begin
            //     // csr_ring_root_avs_readdata
            //     ct_net_in.rpc_data.argv <= {csr_ring_root_avs_readdata, 8'hf8, stuckTime[15:0], processedBytes, 7'b0, hasWritten};
            //     ct_net_in.rpc_data.hdr <= hdr;
            //     ct_net_in.rpc_data.hdr.rpc_id <= {8'hf3, hdr.rpc_id[23:16], stuckTime[15:0]};
            //     ct_net_in.valid <= 1'b1;
            // end else begin
            //     csr_ring_root_avs_read <= 1'b0;
            // end

            // avm_channel_id_acl_c_InPipeId_pipe_channel_read_data <= argv[415:408];
            // argv <= (avm_channel_id_acl_c_InPipeId_pipe_channel_read_ready & processedBytes < hdr.argl) ? argv << 8 : argv;
            // processedBytes <= processedBytes + ((avm_channel_id_acl_c_InPipeId_pipe_channel_read_ready & (processedBytes < hdr.argl)) ? 16'd1 : 16'd0);
            // avm_channel_id_acl_c_InPipeId_pipe_channel_read_valid <= (avm_channel_id_acl_c_InPipeId_pipe_channel_read_ready & processedBytes < hdr.argl);
            avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_data <= {7'b0, processedBytes >= hdr.argl, argv[415:408]};
            argv <= (avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready & (processedBytes < hdr.argl)) ? argv << 8 : argv;
            processedBytes <= processedBytes + ((avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready & (processedBytes < hdr.argl)) ? 16'd1 : 16'd0);
            avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid <= ((processedBytes < hdr.argl));



            if(debug == 3'b001 && huffToLzValid) begin
                ct_net_in.rpc_data.argv <= {huffToLz77Data, 8'hf0, stuckTime};
                ct_net_in.rpc_data.hdr <= hdr;
                ct_net_in.valid <= 1'b1;
                ct_net_in.rpc_data.hdr.rpc_id <= {8'hf0, hdr.rpc_id[23:16], stuckTime[15:0]};
            end else if (debug == 3'b010 && lzToByteValid) begin
                ct_net_in.rpc_data.argv <= {lzToByteValid, 8'hf1, stuckTime};
                ct_net_in.rpc_data.hdr <= hdr;
                ct_net_in.rpc_data.hdr.rpc_id <= {8'hf1, hdr.rpc_id[23:16], stuckTime[15:0]};
                ct_net_in.valid <= 1'b1;
            end else if ( debug == 3'b011 && outpipeValid) begin
                ct_net_in.rpc_data.argv <= {outpipe, 8'hf2, stuckTime};
                ct_net_in.rpc_data.hdr <= hdr;
                ct_net_in.rpc_data.hdr.rpc_id <= {8'hf2, hdr.rpc_id[23:16], stuckTime[15:0]};
                ct_net_in.valid <= 1'b1;
            end else if (debug == 3'b100) begin
                ct_net_in.rpc_data.argv <= {argv[415:40], 8'hf3, stuckTime[15:0], processedBytes, 6'b0, processedBytes < hdr.argl, avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready};
                ct_net_in.rpc_data.hdr <= hdr;
                ct_net_in.rpc_data.hdr.rpc_id <= {8'hf3, hdr.rpc_id[23:16], stuckTime[15:0]};
                ct_net_in.valid <= stuckTime[0];
            end
            // end

            //output handling
            // if(avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid) begin
            //     decompArgv <= ((decompArgv << 16) | {399'b0, avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_data});
            //     hasWritten <= 1'b1;
            //     ct_net_in.rpc_data.argv <= {argv[415:400], avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_data, 8'hf3, stuckTime[15:0], processedBytes, 7'b0, hasWritten};
            //     ct_net_in.rpc_data.hdr <= hdr;
            //     ct_net_in.rpc_data.hdr.rpc_id <= {8'hf5, hdr.rpc_id[23:16], stuckTime[15:0]};
            //     ct_net_in.valid <= 1'b1;
            // end

            if(outpipeValid) begin
                // Reassembly is nontrivial
                decompArgv <= (decompArgv << numBytesBits) | (data >> (32-numBytesBits));
                // decompArgv <= ((decompArgv << 16) | {399'b0, outpipe});
                hasWritten <= 1'b1;
                // ct_net_in.rpc_data.argv <= {argv[415:400], outpipe, 8'hf5, stuckTime[15:0], processedBytes, 7'b0, hasWritten};
                // ct_net_in.rpc_data.hdr <= hdr;
                // ct_net_in.rpc_data.hdr.rpc_id <= {8'hf5, hdr.rpc_id[23:16], stuckTime[15:0]};
                // ct_net_in.valid <= 1'b1;
            end

            // if (huffToLzValid) begin
            //      // Reassembly is nontrivial
            //     // decompArgv <= (decompArgv << numBytesBits) | (huffToLz77Data >> (32-numBytesBits));
            //     decompArgv <= ((decompArgv << 16) | {399'b0, outpipe});
            //     hasWritten <= 1'b1;
            //     ct_net_in.rpc_data.argv <= {argv[415:400], huffToLz77Data, 8'hf5, stuckTime[15:0], processedBytes, 7'b0, hasWritten};
            //     ct_net_in.rpc_data.hdr <= hdr;
            //     ct_net_in.rpc_data.hdr.rpc_id <= {8'hf5, hdr.rpc_id[23:16], stuckTime[15:0]};
            //     ct_net_in.valid <= 1'b1;
            // end
            outpipeReady <= 1'b1;
            // avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready <= 1'b1;

            // decompArgv <= argv;
            stuckTime <= stuckTime + 1;

            processingStage <= flag | (stuckTime > 2048) ? Egress : InputOutput;
        end else if (processingStage == Egress) begin
            outpipeReady <= 1'b0;
            ct_net_in.rpc_data.argv <= decompArgv;
            ct_net_in.rpc_data.hdr <= hdr;
            ct_net_in.valid <= 1'b1;
            processingStage <= Ingress;
            hasWritten <= 'b0;
            // avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid <= 1'b0;
            decompArgv <= 416'b0;

        end else begin
            processingStage <= Ingress;
            hasWritten <= 'b0;
        end

        if (reset) begin
            ct_net_in.valid   <= 1'b0;
            processingStage <= Ingress;
            // avm_channel_id_acl_c_InPipeId_pipe_channel_read_valid <= 1'b0;
            processedBytes <= 1'b0;
            argv <= 416'b0;
            decompArgv <= 416'b0;
            hasWritten <= 'b0;
            stuckTime <= 'b0;
            outpipeReady <= 1'b0;
            debug <= 3'b0;
            csr_ring_root_avs_read <= 1'b0;
            // avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid <= 1'b0;
            gzip_writedata <= 64'hffffffff;
            gzip_address <= 5'b00001;
            gzip_write <= 1'b0;
            // avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready <= 1'b0;
        end
    end

logic [7:0] resetStall;
    always_ff @(posedge clk) begin
        if (reset) begin
            csr_ring_root_avs_write <= 1'b1;
            resetStall <= 'd15;
        end else if (resetStall != 0) begin
            if( !csr_ring_root_avs_waitrequest) begin
               resetStall <= resetStall - 1;
            end
        end else if (resetStall == 0) begin
            csr_ring_root_avs_write <= 1'b0;
            resetStall <= 1'b0;
        end
    end

// backpressure whenever we're doing a processing step
assign rpc_ready = processingStage == 3'b0;
// assign avm_channel_id_acl_c_InPipeId_pipe_channel_read_valid = (processingStage == 3'd1);
// assign avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready = 1'b1;
// assign avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid = (processingStage == 3'd2);
// assign huffToLzReady = 1'b1;


//assign avm_channel_id_acl_c_InPipeId_pipe_channel_read_data = ct_net_in.rpc_data[7:0];
// assign avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid = avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready;
assign avm_mem_gmem0_0_port_0_0_rw_readdata = 0;
//assign avm_channel_id_acl_c_InPipeId_pipe_channel_read_data = 0;
//assign avm_channel_id_acl_c_InPipeId_pipe_channel_read_valid = ct_net_in.valid & avm_channel_id_acl_c_InPipeId_pipe_channel_read_ready;
//assign avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready = 0;
// assign csr_ring_root_avs_read = 0;
// assign csr_ring_root_avs_write = 0;
assign csr_ring_root_avs_writedata = 0;
assign csr_ring_root_avs_address = 0;
assign csr_ring_root_avs_byteenable = 0;
assign csr_ring_root_avs_waitrequest = 0;

// gzip_header header (
//     .clk(clk),
//     .reset(reset),

//     .gzip_in(avm_channel_id_acl_c_InPipeId_pipe_channel_read_data),
//     .gzip_len(hdr.argl),
//     .gzip_in_ready(avm_channel_id_acl_c_InPipeId_pipe_channel_read_ready),
//     .gzip_in_valid(avm_channel_id_acl_c_InPipeId_pipe_channel_read_valid),

//     .gzip_out(avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_data),
//     .gzip_out_valid(avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid),
//     .gzip_out_ready(avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready)

// );

logic [63:0] gzip_writedata;
logic [4:0] gzip_address;
logic gzip_write;
logic gzip_wait;

// ip_out_di ip_out_di_inst (
//   // Interface: clock (clock end)
//   .clock                                                                    (clk), // 1-bit clk input
//   // Interface: resetn (reset end)
//   .resetn                                                                   (~reset), // 1-bit reset_n input
//   // Interface: device_exception_bus (conduit end)
//   .device_exception_bus                                                     (device_exception_bus), // 64-bit data output
//   // Interface: kernel_irqs (interrupt end)
//   .kernel_irqs                                                              (kernel_irqs), // 1-bit irq output
//   // Interface: avm_channel_id_acl_c_InPipeId_pipe_channel_read (avalon_streaming sink)
//   .avm_channel_id_acl_c_InPipeId_pipe_channel_read_data                     (avm_channel_id_acl_c_InPipeId_pipe_channel_read_data ), // 8-bit data input
//   .avm_channel_id_acl_c_InPipeId_pipe_channel_read_ready                    ( avm_channel_id_acl_c_InPipeId_pipe_channel_read_ready), // 1-bit ready output
//   .avm_channel_id_acl_c_InPipeId_pipe_channel_read_valid                    ( avm_channel_id_acl_c_InPipeId_pipe_channel_read_valid), // 1-bit valid input
//   // Interface: avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write (avalon_streaming source)
//   .avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_data (avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_data ), // 16-bit data output
//   .avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready(avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready ), // 1-bit ready input
//   .avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid(avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid ), // 1-bit valid output
//   // Interface: csr_ring_root_avs (avalon end)
//   .csr_ring_root_avs_read                                                  (csr_ring_root_avs_read ), // 1-bit read input
//   .csr_ring_root_avs_readdata                                              (csr_ring_root_avs_readdata ), // 64-bit readdata output
//   .csr_ring_root_avs_readdatavalid                                         (csr_ring_root_avs_readdatavalid ), // 1-bit readdatavalid output
//   .csr_ring_root_avs_write                                                 (gzip_write), // 1-bit write input
//   .csr_ring_root_avs_writedata                                             (64'hffffffff ), // 64-bit writedata input
//   .csr_ring_root_avs_address                                               (gzip_address ), // 5-bit address input
//   .csr_ring_root_avs_byteenable                                            (8'hff ), // 8-bit byteenable input
//   .csr_ring_root_avs_waitrequest                                           (gzip_wait)  // 1-bit waitrequest output
// );

`ifdef COMPRESS
ip_out_1_di ip_out_1_di_inst (
  // Interface: clock (clock end)
  .clock                                                                   (clk ), // 1-bit clk input
  // Interface: resetn (reset end)
  .resetn                                                                  (~reset ), // 1-bit reset_n input
  // Interface: device_exception_bus (conduit end)
  .device_exception_bus                                                    (device_exception_bus ), // 64-bit data output
  // Interface: kernel_irqs (interrupt end)
  .kernel_irqs                                                             (kernel_irqs ), // 1-bit irq output
  // Interface: avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_read (avalon_streaming sink)
  .avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_read_data (avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_data ), // 16-bit data input
  .avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_read_ready(avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready ), // 1-bit ready output
  .avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_read_valid(avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_valid ), // 1-bit valid input
  // Interface: avm_channel_id_acl_c_HuffmanToLZ77PipeID_pipe_channel_write (avalon_streaming source)
  .avm_channel_id_acl_c_HuffmanToLZ77PipeID_pipe_channel_write_data        (huffToLz77Data ), // 64-bit data output
  .avm_channel_id_acl_c_HuffmanToLZ77PipeID_pipe_channel_write_ready       (huffToLzReady ), // 1-bit ready input
  .avm_channel_id_acl_c_HuffmanToLZ77PipeID_pipe_channel_write_valid       (huffToLzValid ), // 1-bit valid output
  // Interface: csr_ring_root_avs (avalon end)
  .csr_ring_root_avs_read                                                  (csr_ring_root_avs_read ), // 1-bit read input
  .csr_ring_root_avs_readdata                                              (csr_ring_root_avs_readdata ), // 64-bit readdata output
  .csr_ring_root_avs_readdatavalid                                         (csr_ring_root_avs_readdatavalid ), // 1-bit readdatavalid output
  .csr_ring_root_avs_write                                                 (csr_ring_root_avs_write ), // 1-bit write input
  .csr_ring_root_avs_writedata                                             (64'hffffffff ), // 64-bit writedata input
  .csr_ring_root_avs_address                                               (5'b00001 ), // 5-bit address input
  .csr_ring_root_avs_byteenable                                            (8'hff ), // 8-bit byteenable input
  .csr_ring_root_avs_waitrequest                                           ( )  // 1-bit waitrequest output
);



ip_out_2_di ip_out_2_di_inst (
  // Interface: clock (clock end)
  .clock                                                                (clk ), // 1-bit clk input
  // Interface: resetn (reset end)
  .resetn                                                               (~reset ), // 1-bit reset_n input
  // Interface: device_exception_bus (conduit end)
  .device_exception_bus                                                 (device_exception_bus ), // 64-bit data output
  // Interface: kernel_irqs (interrupt end)
  .kernel_irqs                                                          (kernel_irqs ), // 1-bit irq output
  // Interface: avm_channel_id_acl_c_HuffmanToLZ77PipeID_pipe_channel_read (avalon_streaming sink)
  .avm_channel_id_acl_c_HuffmanToLZ77PipeID_pipe_channel_read_data      (huffToLz77Data ), // 64-bit data input
  .avm_channel_id_acl_c_HuffmanToLZ77PipeID_pipe_channel_read_ready     (huffToLzReady ), // 1-bit ready output
  .avm_channel_id_acl_c_HuffmanToLZ77PipeID_pipe_channel_read_valid     (huffToLzValid ), // 1-bit valid input
  // Interface: avm_channel_id_acl_c_LZ77ToByteStackerPipeID_pipe_channel_write (avalon_streaming source)
  .avm_channel_id_acl_c_LZ77ToByteStackerPipeID_pipe_channel_write_data (lzToByteStack), // 48-bit data output
  .avm_channel_id_acl_c_LZ77ToByteStackerPipeID_pipe_channel_write_ready(lzToByteReady ), // 1-bit ready input
  .avm_channel_id_acl_c_LZ77ToByteStackerPipeID_pipe_channel_write_valid(lzToByteValid ), // 1-bit valid output
  // Interface: csr_ring_root_avs (avalon end)
  .csr_ring_root_avs_read                                                  (1'b0 ), // 1-bit read input
  .csr_ring_root_avs_readdata                                              (csr_ring_root_avs_readdata ), // 64-bit readdata output
  .csr_ring_root_avs_readdatavalid                                         (csr_ring_root_avs_readdatavalid ), // 1-bit readdatavalid output
  .csr_ring_root_avs_write                                                 (csr_ring_root_avs_write ), // 1-bit write input
  .csr_ring_root_avs_writedata                                             (64'hffffffff ), // 64-bit writedata input
  .csr_ring_root_avs_address                                               (5'b00001 ), // 5-bit address input
  .csr_ring_root_avs_byteenable                                            (8'hff ), // 8-bit byteenable input
  .csr_ring_root_avs_waitrequest                                           ( )  // 1-bit waitrequest output
);



// assign outpipeReady = '1;

ip_out_3_di ip_out_3_di_inst (
  // Interface: clock (clock end)
  .clock                                                                (clk ), // 1-bit clk input
  // Interface: resetn (reset end)
  .resetn                                                               (~reset ), // 1-bit reset_n input
  // Interface: device_exception_bus (conduit end)
  .device_exception_bus                                                 (device_exception_bus ), // 64-bit data output
  // Interface: kernel_irqs (interrupt end)
  .kernel_irqs                                                          (kernel_irqs ), // 1-bit irq output
  // Interface: avm_channel_id_acl_c_LZ77ToByteStackerPipeID_pipe_channel_read (avalon_streaming sink)
  .avm_channel_id_acl_c_LZ77ToByteStackerPipeID_pipe_channel_read_data (lzToByteStack ), // 48-bit data input
  .avm_channel_id_acl_c_LZ77ToByteStackerPipeID_pipe_channel_read_ready(lzToByteReady ), // 1-bit ready output
  .avm_channel_id_acl_c_LZ77ToByteStackerPipeID_pipe_channel_read_valid(lzToByteValid ), // 1-bit valid input
  // Interface: avm_channel_id_acl_c_OutPipeId_pipe_channel_write (avalon_streaming source)
  .avm_channel_id_acl_c_OutPipeId_pipe_channel_write_data              (outpipe), // 48-bit data output
  .avm_channel_id_acl_c_OutPipeId_pipe_channel_write_ready             (outpipeReady), // 1-bit ready input
  .avm_channel_id_acl_c_OutPipeId_pipe_channel_write_valid             (outpipeValid), // 1-bit valid output
  // Interface: csr_ring_root_avs (avalon end)
  .csr_ring_root_avs_read                                                  (1'b0 ), // 1-bit read input
  .csr_ring_root_avs_readdata                                              (csr_ring_root_avs_readdata ), // 64-bit readdata output
  .csr_ring_root_avs_readdatavalid                                         (csr_ring_root_avs_readdatavalid ), // 1-bit readdatavalid output
  .csr_ring_root_avs_write                                                 (csr_ring_root_avs_write ), // 1-bit write input
  .csr_ring_root_avs_writedata                                             (64'hffffffff ), // 64-bit writedata input
  .csr_ring_root_avs_address                                               (5'b00001 ), // 5-bit address input
  .csr_ring_root_avs_byteenable                                            (8'hff ), // 8-bit byteenable input
  .csr_ring_root_avs_waitrequest                                           ( )  // 1-bit waitrequest output
);
`endif
    assign error = conn_setup_parsing_error |
                   ct_error |
                   (| device_exception_bus) |
                //    huffToLzValid |
                //    lzToByteValid |
                //    outpipeValid |
                   csr_ring_root_avs_waitrequest;


endmodule
