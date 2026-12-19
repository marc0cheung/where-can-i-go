# MapLibre Native JNI callbacks
-keep class org.maplibre.android.** { *; }
-dontwarn org.maplibre.android.**

# Enums serialized by .name in app_data.json / SharedPreferences / Travel Cards
-keepclassmembers enum com.marcocheung.wherecanigo.ui.VisitPurpose { *; }
-keepclassmembers enum com.marcocheung.wherecanigo.ui.PlannedDurationMode { *; }
-keepclassmembers enum com.marcocheung.wherecanigo.ui.SearchEngine { *; }
-keepclassmembers enum com.marcocheung.wherecanigo.ui.VisaCategory { *; }
-keepclassmembers enum com.marcocheung.wherecanigo.ui.VisaCoverage { *; }
-keepclassmembers enum com.marcocheung.wherecanigo.ui.Continent { *; }
