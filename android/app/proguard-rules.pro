# WorkManager, which Google's ads use, makes its database class by name. Without this the app closes as it opens.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.** { <init>(...); }
