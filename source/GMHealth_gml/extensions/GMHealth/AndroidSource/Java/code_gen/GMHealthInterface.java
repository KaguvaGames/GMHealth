// ##### extgen :: Auto-generated file do not edit!! #####

package ${YYAndroidPackageName};
import ${YYAndroidPackageName}.GMExtWire.GMFunction;
import ${YYAndroidPackageName}.GMExtWire.GMValue;

public interface GMHealthInterface {
    public String __health_native_info_json();
    public void __health_native_permission(String request, GMFunction callback);
    public void __health_native_totals(String request, GMFunction callback);
    public void __health_native_samples(String request, GMFunction callback);
    public void __health_native_changes(String request, GMFunction callback);
    public void __health_native_workout_write(String request, GMFunction callback);
    public void __health_native_workout_delete(String uid, GMFunction callback);
    public void __health_native_pedometer(String request, GMFunction callback);
    public boolean __health_native_open_settings();
    public void __health_native_shutdown();
}