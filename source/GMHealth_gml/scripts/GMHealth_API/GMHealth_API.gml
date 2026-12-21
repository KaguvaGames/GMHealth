// ##### extgen :: Auto-generated file do not edit!! #####

// #####################################################################
// # Macros
// #####################################################################

// #####################################################################
// # Enums
// #####################################################################

// #####################################################################
// # Constructors
// #####################################################################

// #####################################################################
// # Codecs
// #####################################################################

// #####################################################################
// # Functions
// #####################################################################

// Skipping function __health_native_info_json (no wrapper is required)


/**
 * @param {String} _request
 * @param {Function} _callback
 */
function __health_native_permission(_request, _callback)
{
    var __available__ = __GMHealth_is_available();
    if (!__available__) return;

    var __dispatcher__ = __GMHealth_get_dispatcher();

    var __args_buffer__ = __ext_core_get_args_buffer();

    // param: _request, type: String
    if (!is_string(_request)) show_error($"{_GMFUNCTION_} :: _request expected string", true);
    buffer_write(__args_buffer__, buffer_u32, string_byte_length(_request));
    buffer_write(__args_buffer__, buffer_string, _request);

    // param: _callback, type: Function
    if (!is_callable(_callback)) show_error($"{_GMFUNCTION_} :: _callback expected callable type", true);
    var _callback_handle = __ext_core_function_register(_callback, __dispatcher__);
    buffer_write(__args_buffer__, buffer_u64, _callback_handle);

    var __return_value__ = ____health_native_permission(buffer_get_address(__args_buffer__), buffer_tell(__args_buffer__));

    return __return_value__;
}

/**
 * @param {String} _request
 * @param {Function} _callback
 */
function __health_native_totals(_request, _callback)
{
    var __available__ = __GMHealth_is_available();
    if (!__available__) return;

    var __dispatcher__ = __GMHealth_get_dispatcher();

    var __args_buffer__ = __ext_core_get_args_buffer();

    // param: _request, type: String
    if (!is_string(_request)) show_error($"{_GMFUNCTION_} :: _request expected string", true);
    buffer_write(__args_buffer__, buffer_u32, string_byte_length(_request));
    buffer_write(__args_buffer__, buffer_string, _request);

    // param: _callback, type: Function
    if (!is_callable(_callback)) show_error($"{_GMFUNCTION_} :: _callback expected callable type", true);
    var _callback_handle = __ext_core_function_register(_callback, __dispatcher__);
    buffer_write(__args_buffer__, buffer_u64, _callback_handle);

    var __return_value__ = ____health_native_totals(buffer_get_address(__args_buffer__), buffer_tell(__args_buffer__));

    return __return_value__;
}

/**
 * @param {String} _request
 * @param {Function} _callback
 */
function __health_native_samples(_request, _callback)
{
    var __available__ = __GMHealth_is_available();
    if (!__available__) return;

    var __dispatcher__ = __GMHealth_get_dispatcher();

    var __args_buffer__ = __ext_core_get_args_buffer();

    // param: _request, type: String
    if (!is_string(_request)) show_error($"{_GMFUNCTION_} :: _request expected string", true);
    buffer_write(__args_buffer__, buffer_u32, string_byte_length(_request));
    buffer_write(__args_buffer__, buffer_string, _request);

    // param: _callback, type: Function
    if (!is_callable(_callback)) show_error($"{_GMFUNCTION_} :: _callback expected callable type", true);
    var _callback_handle = __ext_core_function_register(_callback, __dispatcher__);
    buffer_write(__args_buffer__, buffer_u64, _callback_handle);

    var __return_value__ = ____health_native_samples(buffer_get_address(__args_buffer__), buffer_tell(__args_buffer__));

    return __return_value__;
}

/**
 * @param {String} _request
 * @param {Function} _callback
 */
function __health_native_changes(_request, _callback)
{
    var __available__ = __GMHealth_is_available();
    if (!__available__) return;

    var __dispatcher__ = __GMHealth_get_dispatcher();

    var __args_buffer__ = __ext_core_get_args_buffer();

    // param: _request, type: String
    if (!is_string(_request)) show_error($"{_GMFUNCTION_} :: _request expected string", true);
    buffer_write(__args_buffer__, buffer_u32, string_byte_length(_request));
    buffer_write(__args_buffer__, buffer_string, _request);

    // param: _callback, type: Function
    if (!is_callable(_callback)) show_error($"{_GMFUNCTION_} :: _callback expected callable type", true);
    var _callback_handle = __ext_core_function_register(_callback, __dispatcher__);
    buffer_write(__args_buffer__, buffer_u64, _callback_handle);

    var __return_value__ = ____health_native_changes(buffer_get_address(__args_buffer__), buffer_tell(__args_buffer__));

    return __return_value__;
}

/**
 * @param {String} _request
 * @param {Function} _callback
 */
function __health_native_workout_write(_request, _callback)
{
    var __available__ = __GMHealth_is_available();
    if (!__available__) return;

    var __dispatcher__ = __GMHealth_get_dispatcher();

    var __args_buffer__ = __ext_core_get_args_buffer();

    // param: _request, type: String
    if (!is_string(_request)) show_error($"{_GMFUNCTION_} :: _request expected string", true);
    buffer_write(__args_buffer__, buffer_u32, string_byte_length(_request));
    buffer_write(__args_buffer__, buffer_string, _request);

    // param: _callback, type: Function
    if (!is_callable(_callback)) show_error($"{_GMFUNCTION_} :: _callback expected callable type", true);
    var _callback_handle = __ext_core_function_register(_callback, __dispatcher__);
    buffer_write(__args_buffer__, buffer_u64, _callback_handle);

    var __return_value__ = ____health_native_workout_write(buffer_get_address(__args_buffer__), buffer_tell(__args_buffer__));

    return __return_value__;
}

/**
 * @param {String} _uid
 * @param {Function} _callback
 */
function __health_native_workout_delete(_uid, _callback)
{
    var __available__ = __GMHealth_is_available();
    if (!__available__) return;

    var __dispatcher__ = __GMHealth_get_dispatcher();

    var __args_buffer__ = __ext_core_get_args_buffer();

    // param: _uid, type: String
    if (!is_string(_uid)) show_error($"{_GMFUNCTION_} :: _uid expected string", true);
    buffer_write(__args_buffer__, buffer_u32, string_byte_length(_uid));
    buffer_write(__args_buffer__, buffer_string, _uid);

    // param: _callback, type: Function
    if (!is_callable(_callback)) show_error($"{_GMFUNCTION_} :: _callback expected callable type", true);
    var _callback_handle = __ext_core_function_register(_callback, __dispatcher__);
    buffer_write(__args_buffer__, buffer_u64, _callback_handle);

    var __return_value__ = ____health_native_workout_delete(buffer_get_address(__args_buffer__), buffer_tell(__args_buffer__));

    return __return_value__;
}

/**
 * @param {String} _request
 * @param {Function} _callback
 */
function __health_native_pedometer(_request, _callback)
{
    var __available__ = __GMHealth_is_available();
    if (!__available__) return;

    var __dispatcher__ = __GMHealth_get_dispatcher();

    var __args_buffer__ = __ext_core_get_args_buffer();

    // param: _request, type: String
    if (!is_string(_request)) show_error($"{_GMFUNCTION_} :: _request expected string", true);
    buffer_write(__args_buffer__, buffer_u32, string_byte_length(_request));
    buffer_write(__args_buffer__, buffer_string, _request);

    // param: _callback, type: Function
    if (!is_callable(_callback)) show_error($"{_GMFUNCTION_} :: _callback expected callable type", true);
    var _callback_handle = __ext_core_function_register(_callback, __dispatcher__);
    buffer_write(__args_buffer__, buffer_u64, _callback_handle);

    var __return_value__ = ____health_native_pedometer(buffer_get_address(__args_buffer__), buffer_tell(__args_buffer__));

    return __return_value__;
}

// Skipping function __health_native_open_settings (no wrapper is required)


// Skipping function __health_native_shutdown (no wrapper is required)


/// @ignore
function __GMHealth_get_decoders()
{
    static __decoders__ = [];
    return __decoders__;
}
/// @ignore
function __GMHealth_get_dispatcher()
{
    static __dispatcher__ = new __GMNativeFunctionDispatcher(__GMHealth_invocation_handler, __GMHealth_get_decoders());
    return __dispatcher__;
}
/// @ignore
function __GMHealth_is_available()
{
    static __available__ = extension_exists("GMHealth");
    return __available__;
}
// #####################################################################
// # Exports
// #####################################################################

#export __health_native_permission, __health_native_totals, __health_native_samples, __health_native_changes, __health_native_workout_write, __health_native_workout_delete, __health_native_pedometer
