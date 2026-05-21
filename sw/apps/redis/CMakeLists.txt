PREPEND(PREP_SOURCES ${ROOT_DIR} ${SOURCES})
include(../common.cmake)

# Generate RPC stubs
SET(KVS_IDL_FILENAME ${CMAKE_CURRENT_SOURCE_DIR}/../kvs_client/kvs.dproto)
execute_process(COMMAND python3 rpc_gen.py ${KVS_IDL_FILENAME} ${CMAKE_CURRENT_BINARY_DIR}
                WORKING_DIRECTORY ${RPC_CODEGEN_PATH}
                RESULT_VARIABLE STUB_CODEGEN_RESULT)
if(NOT STUB_CODEGEN_RESULT EQUAL "0")
        message(FATAL_ERROR "failed to generate RPC stubs")
endif()

include_directories(${CMAKE_CURRENT_BINARY_DIR})
link_directories(${CMAKE_CURRENT_BINARY_DIR})

include_directories(${CMAKE_CURRENT_BINARY_DIR} ${CMAKE_CURRENT_BINARY_DIR}/../kvs_client_grpc)
link_directories(${CMAKE_CURRENT_BINARY_DIR} ${CMAKE_CURRENT_BINARY_DIR}/../kvs_client_grpc)

FIND_PACKAGE(Boost)
IF (Boost_FOUND)
    INCLUDE_DIRECTORIES(${Boost_INCLUDE_DIR})
    ADD_DEFINITIONS( "-DHAS_BOOST" )
ENDIF()

# Build a special ldagger for redis that contains cpp wrapper symbols
add_library(dagger-redis SHARED ${PREP_SOURCES} cpp/memcached_cpp_wrapper.cc)
target_compile_definitions(dagger-redis  PRIVATE PROFILE_LATENCY=1)
target_link_libraries(dagger-redis  ${FPGA_LIBS} ${LIBRARIES} 
	${_GRPC_GRPCPP}
	${_PROTOBUF_LIBPROTOBUF}
-lboost_iostreams -lz -shared
kvs_grpc_proto
)

# Build memcached server
SET(REDIS_MAKE_CMD REDIS_CFLAGS="-I${CMAKE_CURRENT_SOURCE_DIR}/cpp"
	                   REDIS_CFLAGS+="-I${CMAKE_CURRENT_BINARY_DIR}"
                           REDIS_CFLAGS+="-I${CMAKE_CURRENT_SOURCE_DIR}/../../src"
	                   REDIS_LDFLAGS="-L${CMAKE_CURRENT_BINARY_DIR}"
	                   REDIS_LIBS="-ldagger-redis"
	                   REDIS_LIBS+="-lhugetlbfs"
	                   REDIS_LIBS+="-levent"
	                   REDIS_LIBS+="-pthread"
			   )


add_custom_target(redis_server ALL
                  /usr/bin/make -f "${CMAKE_CURRENT_SOURCE_DIR}/redis-stable/Makefile" ${REDIS_MAKE_CMD}
                  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}/redis-stable)
add_dependencies(redis_server dagger-redis)
