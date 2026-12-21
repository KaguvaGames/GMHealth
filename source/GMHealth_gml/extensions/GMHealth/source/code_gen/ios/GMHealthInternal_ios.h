// ##### extgen :: Auto-generated file do not edit!! #####

#pragma once
#import <Foundation/Foundation.h>

#include <cstdint>
#include <string_view>
#include <vector>
#include <array>
#include <optional>
#include "core/GMExtWire.h"

namespace gm_consts
{
}


namespace gm_enums
{
}


namespace gm_structs
{

}

namespace gm::wire::codec
{
}

namespace gm::wire::details
{
}

@protocol GMHealthInterface <NSObject>
- (std::string)__health_native_info_json;
- (void)__health_native_permission:(std::string_view)request callback:(gm::wire::GMFunction)callback;
- (void)__health_native_totals:(std::string_view)request callback:(gm::wire::GMFunction)callback;
- (void)__health_native_samples:(std::string_view)request callback:(gm::wire::GMFunction)callback;
- (void)__health_native_changes:(std::string_view)request callback:(gm::wire::GMFunction)callback;
- (void)__health_native_workout_write:(std::string_view)request callback:(gm::wire::GMFunction)callback;
- (void)__health_native_workout_delete:(std::string_view)uid callback:(gm::wire::GMFunction)callback;
- (void)__health_native_pedometer:(std::string_view)request callback:(gm::wire::GMFunction)callback;
- (bool)__health_native_open_settings;
- (void)__health_native_shutdown;
@end


@interface GMHealthInternal : NSObject
- (char*)__EXT_NATIVE____health_native_info_json;
- (double)__EXT_NATIVE____health_native_permission:(char*)__arg_buffer arg1:(double)__arg_buffer_length;
- (double)__EXT_NATIVE____health_native_totals:(char*)__arg_buffer arg1:(double)__arg_buffer_length;
- (double)__EXT_NATIVE____health_native_samples:(char*)__arg_buffer arg1:(double)__arg_buffer_length;
- (double)__EXT_NATIVE____health_native_changes:(char*)__arg_buffer arg1:(double)__arg_buffer_length;
- (double)__EXT_NATIVE____health_native_workout_write:(char*)__arg_buffer arg1:(double)__arg_buffer_length;
- (double)__EXT_NATIVE____health_native_workout_delete:(char*)__arg_buffer arg1:(double)__arg_buffer_length;
- (double)__EXT_NATIVE____health_native_pedometer:(char*)__arg_buffer arg1:(double)__arg_buffer_length;
- (double)__EXT_NATIVE____health_native_open_settings;
- (double)__EXT_NATIVE____health_native_shutdown;
- (double)__EXT_NATIVE__GMHealth_invocation_handler:(char*)__ret_buffer arg1:(double)__ret_buffer_length;
@end


