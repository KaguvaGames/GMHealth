"""Writes extensions/GMHealth/GMHealth.yy: the files per platform, the options, and what they put into the Android
manifest, the Gradle file, Info.plist and the iOS entitlements. The function list is extgen's: it is kept as it is.
Run after every extgen run (tools/extgen_on_mac.sh does) and when the options change:  python tools/make_ext_yy.py"""
import json, os, re, sys, uuid
sys.dont_write_bytecode = True

N = "GMHealth"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
YY = os.path.join(ROOT, "source", N + "_gml", "extensions", N, N + ".yy")
ALL = -1                # the options are readable on every platform (extension_get_option_value)
IOS, ANDROID = 4, 8
PHONES = IOS | ANDROID  # native code: phones only, the GML script answers everywhere else

old = {}
if os.path.exists(YY):
    old = json.loads(re.sub(r",(\s*[}\]])", r"\1", open(YY, encoding="utf-8").read()))
funcs = next((f["functions"] for f in old.get("files", []) if f["filename"] == N + ".ext"), [])

BOOL, STRING, LABEL, LIST = 0, 2, 5, 6


def opt(name, kind, default, display, desc="", items=()):
    return {"$GMExtensionOption": "", "%Name": name, "defaultValue": default, "description": desc, "displayName": display,
            "exportToINI": False, "extensionId": None, "guid": str(uuid.uuid5(uuid.NAMESPACE_URL, "gmhealth-option-" + name)),
            "hidden": False, "listItems": list(items), "name": name, "optType": kind, "resourceType": "GMExtensionOption",
            "resourceVersion": "2.0"}


def label(name, text):
    return opt("__label_" + name, LABEL, "", text)


def text(name, default, display, desc):
    return opt(name, STRING, default, display, desc)


def tick(name, display, desc="", default="False"):
    return opt(name, BOOL, default, display, desc)


options = [
    label("store", "HEALTH STORE (Apple Health, Health Connect)"),
    tick("HealthStore", "Use the health store",
         "Off: nothing of Apple Health or Health Connect goes into the game, whatever is ticked below. iOS: also adds the "
         "HealthKit entitlement, which needs the HealthKit capability on your App ID (developer.apple.com).", "True"),
    label("read", "WHAT THE GAME READS. Tick only what it needs: both stores check it"),
    tick("ReadSteps", "Steps", "", "True"),
    tick("ReadDistance", "Walking and running distance"),
    tick("ReadFloors", "Floors climbed"),
    tick("ReadActiveEnergy", "Active energy (kcal)"),
    tick("ReadWorkouts", "Workouts"),
    tick("ReadHeartRate", "Heart rate"),
    tick("ReadSleep", "Sleep"),
    tick("AndroidHistory", "Android: older than 30 days",
         "Without it Health Connect only gives data from 30 days before the player's first yes. Google wants a reason for it."),
    label("write", "WHAT THE GAME WRITES"),
    tick("WriteWorkouts", "Workouts made in the game"),
    tick("WriteWorkoutEnergy", "... with their energy", "Only together with workouts."),
    tick("WriteWorkoutDistance", "... with their distance", "Only together with workouts."),
    label("walk", "THE PHONE'S OWN STEP COUNTER (no health store)"),
    tick("Pedometer", "Use the step counter", "health_pedometer_today()"),
    label("texts", "TEXTS THE PLAYER SEES"),
    text("IOSReadReason", "Your steps make the game move forward.", "iOS: reason for reading",
         "Shown on Apple's permission screen. Say what the game does with the data. Write &amp; for &, &lt; for <."),
    text("IOSWriteReason", "Workouts you do in the game can be saved to Apple Health.", "iOS: reason for writing",
         "Shown on Apple's permission screen."),
    text("IOSMotionReason", "Your steps make the game move forward.", "iOS: reason for the step counter", "Shown when the step counter is asked for."),
    text("AndroidPrivacyText", "This game reads the activity data you allow to give you rewards in the game. It stays on your device.",
         "Android: privacy page", "Shown when the player taps the privacy policy link on Health Connect's screen. It must be true. "
         "Write &amp; for &, &lt; for <, &quot; for a double quote."),
    text("PrivacyPolicyURL", "", "Android: address of your privacy policy", "https://... Google Play wants the same address as in your store listing."),
]
O = "${YYEXTOPT_" + N + "_"


def when(option, inner):
    return f"<toExpand condition='{O}{option}}}'>\n{inner}\n</toExpand>\n"


READS = [("ReadSteps", "READ_STEPS"), ("ReadDistance", "READ_DISTANCE"), ("ReadFloors", "READ_FLOORS_CLIMBED"),
         ("ReadActiveEnergy", "READ_ACTIVE_CALORIES_BURNED"), ("ReadWorkouts", "READ_EXERCISE"), ("ReadHeartRate", "READ_HEART_RATE"),
         ("ReadSleep", "READ_SLEEP"), ("AndroidHistory", "READ_HEALTH_DATA_HISTORY")]


def perm(name):
    return f'<uses-permission android:name="android.permission.health.{name}" />'


manifest = "".join(when(o, perm(p)) for o, p in READS) + when("WriteWorkouts", perm("WRITE_EXERCISE")
    + "\n" + when("WriteWorkoutEnergy", perm("WRITE_ACTIVE_CALORIES_BURNED")) + when("WriteWorkoutDistance", perm("WRITE_DISTANCE")))
android = f"""
<YYAndroidManifestManifestInject>
<uses-sdk tools:overrideLibrary="androidx.health.connect.client" />
<queries><package android:name="com.google.android.apps.healthdata" /></queries>
{when("HealthStore", manifest)}{when("Pedometer", '<uses-permission android:name="android.permission.ACTIVITY_RECOGNITION" />' + chr(10) + '<uses-feature android:name="android.hardware.sensor.stepcounter" android:required="false" />')}</YYAndroidManifestManifestInject>

<YYAndroidManifestApplicationInject>
{when("Pedometer", '<meta-data android:name="gmhealth.pedometer" android:value="1" />')}{when("HealthStore", f"""<meta-data android:name="gmhealth.privacy_text" android:value="{O}AndroidPrivacyText}}" />
<meta-data android:name="gmhealth.privacy_url" android:value="{O}PrivacyPolicyURL}}" />
<activity android:name=".GMHealthPrivacyActivity" android:exported="true" android:theme="@android:style/Theme.DeviceDefault.Light.NoActionBar">
<intent-filter><action android:name="androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE" /></intent-filter>
</activity>
<activity-alias android:name=".GMHealthPermissionUsage" android:exported="true" android:targetActivity=".GMHealthPrivacyActivity" android:permission="android.permission.START_VIEW_PERMISSION_USAGE">
<intent-filter><action android:name="android.intent.action.VIEW_PERMISSION_USAGE" /><category android:name="android.intent.category.HEALTH_PERMISSIONS" /></intent-filter>
</activity-alias>""")}</YYAndroidManifestApplicationInject>

<YYAndroidGradleAndroid>
    compileOptions {{
        sourceCompatibility JavaVersion.VERSION_17
        targetCompatibility JavaVersion.VERSION_17
    }}
    kotlinOptions {{
        jvmTarget = "17"
    }}
</YYAndroidGradleAndroid>

<YYAndroidGradleDependencies>
    implementation "org.jetbrains.kotlin:kotlin-stdlib:$kotlin_version"
    implementation "org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2"
    implementation "androidx.health.connect:connect-client:1.1.0"
</YYAndroidGradleDependencies>

<YYAndroidTopLevelGradleBuildscript>
    ext.kotlin_version = "2.2.21"

    dependencies {{
        classpath "org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlin_version"
    }}
</YYAndroidTopLevelGradleBuildscript>
"""


def flag(option, key):
    return when(option, f"<key>{key}</key>\n<true/>")


IOS_READS = ["ReadSteps", "ReadDistance", "ReadFloors", "ReadActiveEnergy", "ReadWorkouts", "ReadHeartRate", "ReadSleep"]
plist = flag("HealthStore", "GMHealthStore") + when("HealthStore",
    f"<key>NSHealthShareUsageDescription</key>\n<string>{O}IOSReadReason}}</string>\n" + "".join(flag(o, "GMHealth" + o) for o in IOS_READS)
    + when("WriteWorkouts", f"<key>GMHealthWriteWorkouts</key>\n<true/>\n<key>NSHealthUpdateUsageDescription</key>\n<string>{O}IOSWriteReason}}</string>\n"
           + flag("WriteWorkoutEnergy", "GMHealthWriteEnergy") + flag("WriteWorkoutDistance", "GMHealthWriteDistance"))) \
    + when("Pedometer", f"<key>GMHealthPedometer</key>\n<true/>\n<key>NSMotionUsageDescription</key>\n<string>{O}IOSMotionReason}}</string>")
ios = f"""
<YYIosPlist>
{plist}</YYIosPlist>
<YYIosEntitlements>
{when("HealthStore", "<key>com.apple.developer.healthkit</key>" + chr(10) + "<true/>")}</YYIosEntitlements>
"""


def fw(name, weak=False):
    return {"$GMExtensionFrameworkEntry": "", "%Name": name, "embed": 0, "name": name, "resourceType": "GMExtensionFrameworkEntry",
            "resourceVersion": "2.0", "weakReference": weak}


d = {
    "$GMExtension": "", "%Name": N, "androidactivityinject": None, "androidclassname": N,
    "androidcodeinjection": android.replace("\n", "\r\n"), "androidinject": None, "androidmanifestinject": None,
    "androidPermissions": [], "androidProps": True,
    "androidsourcedir": "", "author": "Kaguva Games", "classname": N, "copyToTargets": ALL,
    "description": "For use with Apple Health (HealthKit) and Health Connect: steps, distance, workouts and more for games that reward "
                   "moving. Not a medical product. Not made or endorsed by Apple or Google.",
    "exportToGame": True, "extensionVersion": "1.0.0",
    "files": [{"$GMExtensionFile": "v1", "%Name": "", "constants": [], "copyToTargets": PHONES, "filename": N + ".ext", "final": "",
               "functions": funcs, "init": "", "kind": 4, "name": "", "origname": "",
               "ProxyFiles": [],
               "resourceType": "GMExtensionFile", "resourceVersion": "2.0", "uncompress": False, "usesRunnerInterface": False}],
    "gradleinject": None, "hasConvertedCodeInjection": True, "helpfile": "", "HTML5CodeInjection": "", "html5Props": False,
    "IncludedResources": [], "installdir": "", "iosCocoaPodDependencies": "", "iosCocoaPods": "",
    "ioscodeinjection": ios.replace("\n", "\r\n"), "iosdelegatename": "", "iosplistinject": "", "iosProps": True,
    "iosSystemFrameworkEntries": [fw("HealthKit.framework", True), fw("CoreMotion.framework")],
    "iosThirdPartyFrameworkEntries": [fw(N + ".xcframework")],
    "license": "", "maccompilerflags": "", "maclinkerflags": "", "macsourcedir": "", "name": N, "options": options,
    "optionsFile": "options.json", "packageId": "", "parent": {"name": N, "path": "folders/" + N + ".yy"}, "productId": "",
    "resourceType": "GMExtension", "resourceVersion": "2.0", "sourcedir": "", "supportedTargets": -1, "tvosclassname": None,
    "tvosCocoaPodDependencies": "", "tvosCocoaPods": "", "tvoscodeinjection": "", "tvosdelegatename": None,
    "tvosmaccompilerflags": "", "tvosmaclinkerflags": "", "tvosplistinject": None, "tvosProps": False,
    "tvosSystemFrameworkEntries": [], "tvosThirdPartyFrameworkEntries": [],
}
with open(YY, "w", encoding="utf-8", newline="\n") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
# The demo ticks everything (its own choice, kept outside the extension): options/extensions/GMHealth.json
cfg = {o["guid"]: {"Default": {"value": "True"}} for o in options if o["optType"] == BOOL and o["defaultValue"] != "True"}
CFG = os.path.join(ROOT, "source", N + "_gml", "options", "extensions", N + ".json")
os.makedirs(os.path.dirname(CFG), exist_ok=True)
with open(CFG, "w", encoding="utf-8", newline="\n") as f:
    json.dump({"$GMExtensionConfigSet": "GMExtensionConfigSet", "configurables": cfg}, f, indent=2)
    f.write("\n")
print("wrote", YY, len(funcs), "functions", len(options), "options")
