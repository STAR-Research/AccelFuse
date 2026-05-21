#include "rpc_server_thread.h"

#include <assert.h>
#include <immintrin.h>
#include <unistd.h>

#include <iostream>

#include "config.h"
#include "logger.h"
#include "rpc_header.h"
#include "utils.h"
#include <boost/iostreams/filtering_streambuf.hpp>
#include <boost/iostreams/copy.hpp>
#include <boost/iostreams/filter/gzip.hpp>
#include <sstream>
#include <bitset>
#include <cstdlib>

#include "kvs.grpc.pb.h"

namespace dagger {

RpcServerThread::RpcServerThread(const Nic* nic, size_t nic_flow_id,
                                 uint16_t thread_id,
                                 const RpcServerCallBack_Base* callback)
    : thread_id_(thread_id),
      nic_(nic),
      nic_flow_id_(nic_flow_id),
      server_callback_(callback) {
#ifdef NIC_CCIP_MMIO
  if (cfg::nic::l_tx_queue_size != 0) {
    FRPC_ERROR("In MMIO mode, only one entry in the tx queue is allowed\n");
  }
  srand(0);
#endif

  // Allocate queues in the nic.
  tx_queue_ = TxQueue(nic_->get_tx_flow_buffer(nic_flow_id_),
                      nic_->get_mtu_size_bytes(), cfg::nic::l_tx_queue_size);
  tx_queue_.init();

  rx_queue_ = RxQueue(nic_->get_rx_flow_buffer(nic_flow_id_),
                      nic_->get_mtu_size_bytes(), cfg::nic::l_rx_queue_size);
  rx_queue_.init();

#ifdef NIC_CCIP_DMA
  current_batch_ptr = 0;
  batch_counter = 0;
#endif

  FRPC_INFO("Thread %d is created\n", thread_id_);
}

RpcServerThread::~RpcServerThread() {}

int RpcServerThread::register_connection(ConnectionId c_id,
                                         const IPv4& server_addr) {
  return nic_->add_connection(c_id, server_addr, 0);
}

int RpcServerThread::remove_connection(ConnectionId c_id) {
  return nic_->close_connection(c_id);
}

int RpcServerThread::start_listening(int pin_cpu) {
  stop_signal_ = 0;
  thread_ = std::thread(&RpcServerThread::_PullListen, this);

  // Pin thread to a certain CPU core
  if (pin_cpu != -1) {
    cpu_set_t cpuset;
    CPU_ZERO(&cpuset);
    CPU_SET(pin_cpu, &cpuset);
    int rc = pthread_setaffinity_np(thread_.native_handle(), sizeof(cpu_set_t),
                                    &cpuset);
    if (rc != 0) {
      FRPC_ERROR("Failed to pin thread %d to CPU %d\n", thread_id_, pin_cpu);
      return 1;
    }
  }

  return 0;
}

void RpcServerThread::stop_listening() {
  stop_signal_ = 1;
  thread_.join();
}

// Pull-based listening on the dispatch thread.
void RpcServerThread::_PullListen() {
  FRPC_INFO("Thread %d is listening now on CPU %d\n", thread_id_,
            sched_getcpu());
  //if (rx_queue_.get_read_pt1 >= nic_->get_rx_buff_end()) {
    // FRPC_ERROR("Nic rx buffer overflow \n");
  //    assert(false);
 // }

  constexpr size_t batch_size = 1 << cfg::nic::l_rx_batch_size;

  volatile RpcPckt* req_pckt;

	kvs_rpc::SetRequest serialized;
	std::string ser_proto;
	
    serialized.set_timestamp(1000);
    serialized.set_key("key");
    serialized.set_value("value");
    serialized.SerializeToString(&ser_proto);

kvs_rpc::SetRequest unserialized;
  int count = 0;
  while (!stop_signal_) {
    RpcPckt req_pckt_1[batch_size] __attribute__((aligned(64)));
    for (int i = 0; i < batch_size && !stop_signal_; ++i) {
      // wait response
      uint32_t rx_rpc_id;
      req_pckt = reinterpret_cast<volatile RpcPckt*>(
          rx_queue_.get_read_ptr(rx_rpc_id));
          // && (int)(((req_pckt + i)->argv)[0]) == 0 && (count == 0 || (count+1) %5 !=0)
      uint64_t waiting = 1;
      uint32_t start_poll = dagger::utils::rdtsc();
      while (
          (req_pckt->hdr.ctl.valid == 0 || req_pckt->hdr.rpc_id == rx_rpc_id )  &&
          !stop_signal_) {
            // waiting++;
      		req_pckt = reinterpret_cast<volatile RpcPckt*>(
          		rx_queue_.get_read_ptr(rx_rpc_id));
          if(waiting % 10000 == 0) {
          FRPC_INFO("Packet w/ valid=%d, id=%d\n", req_pckt->hdr.ctl.valid, req_pckt->hdr.rpc_id >> 16);
          std::cout << "DEBUG: recv packet: ********* "
              << "\n hdr.ctl.req_type: " << (int)((req_pckt +
              i)->hdr.ctl.req_type)
              << "\n hdr.ctl.valid: " << (int)((req_pckt +
              i)->hdr.ctl.valid)
              << "\n hdr.ctl.valid: " << (int)((req_pckt +
              i)->hdr.ctl.req_type)
              << "\n hdr.ctl.valid: " << (int)((req_pckt +
              i)->hdr.ctl.update_flag)
              << "\n hdr.argl: " << (int)((req_pckt + i)->hdr.argl)
              << "\n hdr.c_id: " << (int)((req_pckt + i)->hdr.c_id)
              << "\n hdr.rpc_id: " << std::hex << (int)((req_pckt + i)->hdr.rpc_id) << std::dec
              << "\n hdr.fn_id: " << (int)((req_pckt + i)->hdr.fn_id)
              << "\n argv: ";
          for (int j=0; j<= cfg::sys::cl_size_bytes - rpc_header_size_bytes;
          ++j) {
              std::cout << std::bitset<8>((int)(((req_pckt + i)->argv)[j])) << " ";
          }
          
          std::cout << "\n **************** " << std::endl;
          break;

          }

      }

      uint32_t end_poll = dagger::utils::rdtsc();
      // std::cout << "[CQ]\t" << req_pckt->hdr.rpc_id << "\t" << start_poll << "\t" << end_poll << "\n";

      FRPC_INFO("Got rpc %d, %d\n", count, req_pckt->hdr.rpc_id >> 16);
      count++;
      if (stop_signal_) continue;

      rx_queue_.update_rpc_id(req_pckt->hdr.rpc_id);

      //req_pckt_1[i] = *const_cast<RpcPckt*>(req_pckt);


      _mm512_store_si512(reinterpret_cast<__m512i*>(req_pckt_1+i),
		       *(reinterpret_cast<__m512i*>(const_cast<RpcPckt*>(req_pckt))));
      //_mm256_store_si256(&req_pckt_1[i],
      //*(reinterpret_cast<__m256i*>(req_pckt)));
      //_mm256_store_si256(reinterpret_cast<__m256i*>(&req_pckt_1[i] + 32),
      //                   *(reinterpret_cast<__m256i*>(req_pckt + 32)));
    }
    if (stop_signal_) continue;
    for (int i = 0; i < batch_size; ++i) {
	    /*
           std::cout << "DEBUG: recv packet: ********* "
               << "\n hdr.ctl.req_type: " << (int)((req_pckt_1 +
               i)->hdr.ctl.req_type)
               << "\n hdr.ctl.valid: " << (int)((req_pckt_1 +
               i)->hdr.ctl.valid)
               << "\n hdr.argl: " << (int)((req_pckt_1 + i)->hdr.argl)
               << "\n hdr.c_id: " << (int)((req_pckt_1 + i)->hdr.c_id)
               << "\n hdr.rpc_id: " << std::hex << (int)((req_pckt_1 + i)->hdr.rpc_id) << std::dec
               << "\n hdr.fn_id: " << (int)((req_pckt_1 + i)->hdr.fn_id)
               << "\n argv: ";
           for (int j=0; j<cfg::sys::cl_size_bytes - rpc_header_size_bytes;
           ++j) {
               std::cout << std::bitset<8>((int)(((req_pckt_1 + i)->argv)[j])) << " ";
           }
           std::cout << "\n **************** " << std::endl;
      */
	   RpcPckt* rcvd = new RpcPckt;
      memcpy(rcvd, req_pckt_1+i, sizeof(RpcPckt));
      #if COMPRESS
      if ((int)(req_pckt_1+i)->hdr.argl > 0){
        std::string args;
        uint32_t start_time = dagger::utils::rdtsc();
        
        std::stringstream value;
        std::cout << "Start" << std::endl;
        for (int j = 0; j < (int)(req_pckt_1+i)->hdr.argl; j++ ) {
       //   std::cout << std::hex << static_cast<unsigned int>(static_cast<unsigned char>((req_pckt_1+i)->argv[j])) << " ";
          value << reinterpret_cast<char *>((req_pckt_1+i)->argv)[j];
        }
        std::cout << std::dec << std::endl;
        //value << reinterpret_cast<char *>((req_pckt_1+i)->argv);
       /* for (char ch : value.str() ) {
        std::cout << std::hex << static_cast<unsigned int>(static_cast<unsigned char>((ch))) << " ";
        value << reinterpret_cast<char *>((req_pckt_1+i)->argv)[i];
        }*/
        std::cout << std::dec << std::endl;
        // std::cout << value.str() << std::endl;
        // std::string str_val( static_cast<const char *>((req_pckt_1+i)->argv));
        // value << str_val;
        // std::string str_value = value.str();
        // reverse(str_value.begin(), str_value.end());
        std::stringstream decomp_val;
        boost::iostreams::filtering_streambuf<boost::iostreams::input> in;
        in.push(boost::iostreams::gzip_decompressor());
        in.push(value);
        // std::cout << in << std::endl;

        boost::iostreams::copy(in, decomp_val);
        args = decomp_val.str();
        std::cout << "here2" << std::endl;

        // memcpy(req_pckt_1+i, &args, 52);
        std::cout << args.size() << std::endl;
        for (int i = 0; i < args.size() && i < 52; i++) {
          // std::cout << std::dec << i << std::endl;
          (rcvd)->argv[i] = (uint8_t)args.c_str()[i];
        //  std::cout << std::hex << static_cast<unsigned int>(static_cast<unsigned char>((args.c_str()[i]))) << " ";
        }
        std::cout << std::dec << std::endl;
        for(int i = args.size(); i < 52; i++) {
          (req_pckt_1 + i)->argv[i] = 0;
        }
        uint32_t end_time = dagger::utils::rdtsc();
        // std::cout << std::dec << std::endl;
        // std::cout << "fn id = " << (req_pckt_1+i)->hdr.fn_id << std::endl;
        std::cout << "[decompress]\t" << (end_time - start_time)/4.009 << std::endl;
      }

      #endif
      // std::cout << std::hex << (long long) server_callback_ << std::endl;
      // std::cout << "AHHHHH" << std::endl;
      #if ADD_HOPS
      uint64_t target = 0;
      uint64_t start_time = dagger::utils::rdtsc();

      float r = static_cast <float> (rand()) / static_cast <float> (RAND_MAX);
      if (r < 0.215) {
        target = 1;
      } else if (r < 0.49) {
        target = 2;
      } else if (r < 0.596) {
        target= 3;
      } else if (r < 0.72) {
        target = 4;
      } else if (r < 0.77) {
        target = 5;
      } else if (r < 0.93) {
        target = 6;
      } else if (r < 0.955) {
        target = 7;
      } else if (r < 0.97) {
        target = 8;
      } else if (r < 0.98) {
        target = 9;
      } else{
        target = 10;
      }
      r = static_cast <float> (rand()) / static_cast <float> (RAND_MAX);
      if (r < 0.347) {
        target += 1;
      } else if (r < 0.809) {
        target += 2;
      } else if (r < 0.896) {
        target += 3;
      } else if (r < 0.932) {
        target += 4;
      } else if (r < 0.969) {
        target += 5;
      } else if (r < 0.982) {
        target += 6;
      } else if (r < 0.95) {
        target += 7;
      } else if (r < 0.999) {
        target += 8;
      } else{
        target += 9;
      }
      // uint64_t start_time = dagger::utils::rdtsc();
      target = target * 2.4*1000*4;
      
      while(dagger::utils::rdtsc()-start_time < target);
      #endif
	#if DO_SERIALIZE
   	bool success = false; 
    uint32_t start_ts = dagger::utils::rdtsc();
    for ( int i = 0; i < 15; i++) {
    	success = unserialized.ParseFromString(ser_proto);
    }
    uint32_t end_ts = dagger::utils::rdtsc();
    std::cout << "Serialization\t" << (end_ts-start_ts) << std::endl;
#endif
      // std::cout << " waited for " << (dagger::utils::rdtsc() - start_time)/4000 << std::endl;
	  //
      uint32_t start_server = dagger::utils::rdtsc();
      std::cout << "WerWELKFMEDwelmrf\n";
      server_callback_->operator()({thread_id_}, rcvd, tx_queue_);
      uint32_t end_server = dagger::utils::rdtsc();
      std::cout << "[Server]\t"  << rcvd->hdr.rpc_id << "\t" << start_server << "\t" << end_server << "\n";
      // std::cout << "finished operating\n";
    }
  }

  FRPC_INFO("Thread %d is stopped\n", thread_id_);
}

}  // namespace dagger
