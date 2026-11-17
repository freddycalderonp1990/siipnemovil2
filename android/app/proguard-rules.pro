# Conservar anotaciones y atributos necesarios
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# Conservar clases utilizadas por Firebase Crashlytics
-keep class com.google.firebase.crashlytics.** { *; }