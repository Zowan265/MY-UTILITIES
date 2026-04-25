# Flutter Proguard Rules

# Keep Flutter classes
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep local_auth classes
-keep class androidx.biometric.** { *; }

# Keep geolocator classes  
-keep class com.baseflow.geolocator.** { *; }

# Keep flutter_secure_storage classes
-keep class com.it_nomads.fluttersecurestorage.** { *; }

# Keep url_launcher classes
-keep class io.flutter.plugins.urllauncher.** { *; }

# Keep http client classes
-keep class okhttp3.** { *; }
-keep interface okhttp3.** { *; }

# Keep Gson (if used)
-keep class com.google.gson.** { *; }

# Keep model classes (adjust package name as needed)
-keep class com.example.my_utilities.models.** { *; }

# Prevent stripping of methods/fields annotated with certain annotations
-keepattributes *Annotation*

# For native methods
-keepclasseswithmembernames class * {
    native <methods>;
}

# For enums
-keepclassmembers enum * {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}

# For Parcelable
-keepclassmembers class * implements android.os.Parcelable {
    public static final android.os.Parcelable$Creator CREATOR;
}

# For Serializable
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    !static !transient <fields>;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}
