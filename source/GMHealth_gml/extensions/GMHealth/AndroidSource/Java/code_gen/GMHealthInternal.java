// ##### extgen :: Auto-generated file do not edit!! #####

package ${YYAndroidPackageName};

import java.nio.ByteBuffer;
import java.util.*;
import ${YYAndroidPackageName}.GMExtWire;
import ${YYAndroidPackageName}.GMExtWire.GMFunction;
import ${YYAndroidPackageName}.GMExtWire.GMValue;

public abstract class GMHealthInternal extends RunnerSocial {

    private final GMHealthKotlin __kotlin_instance = new GMHealthKotlin();

    private final GMExtWire.DispatchQueue __dispatch_queue = new GMExtWire.DispatchQueue();
    public double __EXT_NATIVE__GMHealth_invocation_handler(ByteBuffer __ret_buffer, double __ret_buffer_length)
    {
        return __dispatch_queue.fetch(__ret_buffer);
    }

    public String __EXT_NATIVE____health_native_info_json()
    {
        String __result = __kotlin_instance.__health_native_info_json();
        return __result;
    }

    public double __EXT_NATIVE____health_native_permission(ByteBuffer __arg_buffer, double __arg_buffer_length)
    {
        GMExtWire.order(__arg_buffer);

        // field: request, type: String
        String request = GMExtWire.readString(__arg_buffer);

        // field: callback, type: Function
        GMFunction callback = GMExtWire.readGMFunction(__arg_buffer, __dispatch_queue);

        __kotlin_instance.__health_native_permission(request, callback);
        return 0;
    }

    public double __EXT_NATIVE____health_native_totals(ByteBuffer __arg_buffer, double __arg_buffer_length)
    {
        GMExtWire.order(__arg_buffer);

        // field: request, type: String
        String request = GMExtWire.readString(__arg_buffer);

        // field: callback, type: Function
        GMFunction callback = GMExtWire.readGMFunction(__arg_buffer, __dispatch_queue);

        __kotlin_instance.__health_native_totals(request, callback);
        return 0;
    }

    public double __EXT_NATIVE____health_native_samples(ByteBuffer __arg_buffer, double __arg_buffer_length)
    {
        GMExtWire.order(__arg_buffer);

        // field: request, type: String
        String request = GMExtWire.readString(__arg_buffer);

        // field: callback, type: Function
        GMFunction callback = GMExtWire.readGMFunction(__arg_buffer, __dispatch_queue);

        __kotlin_instance.__health_native_samples(request, callback);
        return 0;
    }

    public double __EXT_NATIVE____health_native_changes(ByteBuffer __arg_buffer, double __arg_buffer_length)
    {
        GMExtWire.order(__arg_buffer);

        // field: request, type: String
        String request = GMExtWire.readString(__arg_buffer);

        // field: callback, type: Function
        GMFunction callback = GMExtWire.readGMFunction(__arg_buffer, __dispatch_queue);

        __kotlin_instance.__health_native_changes(request, callback);
        return 0;
    }

    public double __EXT_NATIVE____health_native_workout_write(ByteBuffer __arg_buffer, double __arg_buffer_length)
    {
        GMExtWire.order(__arg_buffer);

        // field: request, type: String
        String request = GMExtWire.readString(__arg_buffer);

        // field: callback, type: Function
        GMFunction callback = GMExtWire.readGMFunction(__arg_buffer, __dispatch_queue);

        __kotlin_instance.__health_native_workout_write(request, callback);
        return 0;
    }

    public double __EXT_NATIVE____health_native_workout_delete(ByteBuffer __arg_buffer, double __arg_buffer_length)
    {
        GMExtWire.order(__arg_buffer);

        // field: uid, type: String
        String uid = GMExtWire.readString(__arg_buffer);

        // field: callback, type: Function
        GMFunction callback = GMExtWire.readGMFunction(__arg_buffer, __dispatch_queue);

        __kotlin_instance.__health_native_workout_delete(uid, callback);
        return 0;
    }

    public double __EXT_NATIVE____health_native_pedometer(ByteBuffer __arg_buffer, double __arg_buffer_length)
    {
        GMExtWire.order(__arg_buffer);

        // field: request, type: String
        String request = GMExtWire.readString(__arg_buffer);

        // field: callback, type: Function
        GMFunction callback = GMExtWire.readGMFunction(__arg_buffer, __dispatch_queue);

        __kotlin_instance.__health_native_pedometer(request, callback);
        return 0;
    }

    public double __EXT_NATIVE____health_native_open_settings()
    {
        boolean __result = __kotlin_instance.__health_native_open_settings();
        return __result ? 1.0 : 0.0;
    }

    public double __EXT_NATIVE____health_native_shutdown()
    {
        __kotlin_instance.__health_native_shutdown();
        return 0;
    }

}