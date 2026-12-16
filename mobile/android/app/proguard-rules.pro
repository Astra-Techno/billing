# Extra R8 rules for release builds. Flutter adds its own rules first, and
# mobile_scanner (ML Kit) ships its rules with the library.

# The Flutter engine refers to Play Core for deferred components, which this
# app doesn't use. Without this, R8 stops on the missing classes.
-dontwarn com.google.android.play.core.**

# Our two method channels (printer and phone name) are looked up by name
# from Dart, not by reflection, so nothing else needs keeping.
