#include "memcached_cpp_wrapper.h"

#include "rpc_server_callback.h"
#include "rpc_threaded_server.h"

#include <memory>
#include <iomanip>
#include <iostream>
#include <vector>
#include <unordered_map>

#include "kvs.grpc.pb.h"


static dagger::RpcThreadedServer server(0x00000, 1);

static std::vector<const void*> fn_ptr;
static std::unique_ptr<dagger::RpcServerCallBack> server_callback;
void perf_callback(const std::vector<uint64_t>& counters) {
    uint64_t rps_in = counters[1];
    uint64_t rps_out = counters[0];
    if (rps_in > 0) {
        std::cout << std::fixed << std::setprecision(2) << "Dropped requests: "
                  << 100*(rps_in - rps_out)/(double)rps_in << "%" << std::endl;
    }
}
kvs_rpc::SetRequest serialized;
std::string ser_proto;

int memcached_wrapper_init_and_start_server() {
    // init
    serialized.set_timestamp(1000);
    serialized.set_key("key");
    serialized.set_value("value");
    serialized.SerializeToString(&ser_proto);

    int res = server.init_nic(0x02);
    if (res != 0)
        return res;

    // start
    res = server.start_nic();
    if (res != 0)
        return res;

    // set and enable perf
    res = server.run_perf_thread({true, true, true}, &perf_callback);
    if (res != 0)
        return res;

    return 0;
}

int memcached_wrapper_open_connection(const char* client_ip,
                                      uint16_t client_port,
                                      uint32_t c_id) {
    dagger::IPv4 client_addr(client_ip, client_port);
    if (server.connect(client_addr, c_id, c_id) != 0) {
        std::cout << "Failed to open connection on server" << std::endl;
        return 1;
    } else {
        std::cout << "Connection is open on server" << std::endl;
        return 0;
    }
}

int (*set_ptr)(char* arg_key, char* arg_value, struct SetResponse* ret);

// #define HW_REASSEMBLY

char key[81] = "_______________________________________________________________________________0";
char value[161] = "+++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++0";
// std::vector<struct SetRequest> partials;
#ifndef HW_REASSEMBLY
std::unordered_map<uint32_t, std::vector<struct SetRequest>> partials;
#else
std:unordered_map<uint32_t, uint32_t> partials;
#endif
uint32_t curr_id = 0;

kvs_rpc::SetRequest unserialized;


int get_partials_size() {
    int count = 0;
    for(const std::pair<const uint32_t, std::vector<struct SetRequest>>& n : partials) {
        count += n.second.size();
    }
    return count;
}
int process_set(struct CallHandler handler,
                struct SetRequest arg, struct SetResponse* ret) {
    uint32_t start_ts = dagger::utils::rdtsc();
    std::cout << "[Net]\t" << arg.timestamp << "\t" << start_ts << std::endl;
   	bool success = false; 
    for ( int i = 0; i < 15; i++) {
    	success = unserialized.ParseFromString(ser_proto);
    }
    uint32_t end_ts = dagger::utils::rdtsc();
    std::cout << "Serialization\t" << (end_ts-start_ts) << std::endl;
    std::cout << success << " serialized data: " << serialized.key() << std::endl;
    int res =  set_ptr(arg.key, arg.value, ret);
    return res;
    uint32_t local_id = arg.timestamp;
    curr_id++;

#ifndef HW_REASSEMBLY
    if (partials.find(local_id) == partials.end()) {
        partials.emplace(local_id, std::vector<struct SetRequest>());
    }
    partials[local_id].push_back(arg);
    // partials.push_back(arg);
    std::cout << "partial:\t" << arg.key << "\t" << arg.value << std::endl;
    if (partials[local_id].size() % 5 == 0) {
        char key[81] = {0};
        char value[161] = {0};
        memcpy(key, partials[local_id][0].key, 16);
        memcpy(key+16, partials[local_id][1].key, 16);
        memcpy(key+32, partials[local_id][2].key, 16);
        memcpy(key+48, partials[local_id][3].key, 16);
        memcpy(key+64, partials[local_id][4].key, 16);


        memcpy(value, partials[local_id][0].value, 32);
        memcpy(value+32, partials[local_id][1].value, 32);
        memcpy(value+64, partials[local_id][2].value, 32);
        memcpy(value+96, partials[local_id][3].value, 32);
        memcpy(value+128, partials[local_id][4].value, 32);

        std::cout << "Holding: \t" << get_partials_size() << std::endl;
        set_ptr(key, value, ret); 

        partials[local_id].clear();
        return 0;
    } else {
        ret->status=1;
        return 1;
    }
#else
    if (partials.find(local_id) == partials.end()) {
        partials.emplace(local_id, 1);
    }
    if (partials[local_id] % 4 == 0) {
        set_ptr(key, value, ret);
        return 0;
    } else {
        return 1;
    }
#endif
}

int memcached_wrapper_register_functions(int (*set)(char* arg_key,
                                                    char* arg_value,
                                                    struct SetResponse*),
                                         int (*get)(struct CallHandler,
                                                    struct GetRequest,
                                                    struct GetResponse*),
                                         int (*populate)(struct CallHandler,
                                                         struct PopulateRequest,
                                                         struct PopulateResponse*)) {
    set_ptr = set;
    fn_ptr.push_back(reinterpret_cast<const void*>(process_set));
    fn_ptr.push_back(reinterpret_cast<const void*>(get));
    fn_ptr.push_back(reinterpret_cast<const void*>(populate));
    std::cout << "size= " << fn_ptr.size() << std::endl;
    server_callback = std::unique_ptr<dagger::RpcServerCallBack>(
                                                new dagger::RpcServerCallBack(fn_ptr));

    return 0;
}

int memcached_wrapper_run_new_listening_thread(int pin_cpu) {
	pin_cpu = pin_cpu % 8;
    int res = server.run_new_listening_thread(server_callback.get(), pin_cpu);
    if (res != 0) {
        std::cout << "Failed to run a new listening thread" << std::endl;
        return res;
    } else {
        std::cout << "New listening thread is running" << std::endl;
        return 0;
    }
}

int memcached_wrapper_set_lb(int lb) {
    server.set_lb(lb);
    return 0;
}
