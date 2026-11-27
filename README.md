# SageTV MiniClient

<a href="https://play.google.com/store/apps/details?id=jvl.sage.miniclient.android.tv.debug">
  <img alt="Get it on Google Play"
       src="https://developer.android.com/images/brand/en_generic_rgb_wo_45.png" />
</a>
 
SageTV MiniClient is an HD Extender (ie, HD300) for Android devices. Using this app, you can connect to your SageTV server like you can with an HD200 or HD300 device. Once connected you will get your familiar SageTV UI as this App basically identifies itself as an HD300 extender.
This client supports the playback of many different Media Formats, and, if hardware decoding is available on the device, then it will be used.

## Supported Hardware
Requires **Android 7.0 (API 24) or higher**.

* Android Phones/Tablets running Android 7.0 and higher
* Android TV running Android 7.0 and higher
* Fire TV running Fire OS 6 and higher (Fire OS 6 is based on Android 7.1)

### No longer supported
Devices running Android 4.4, 5.x or 6.x cannot run current versions. On Fire TV this means
Fire OS 5 hardware, which includes the Fire TV Stick (2nd gen) and the Fire TV Stick Basic
Edition. Fire TV Stick 4K, 4K Max, Stick (3rd gen), Stick Lite and Fire TV Cube are all
Fire OS 6 or later and are unaffected.

The minimum was raised from Android 5.0 to 7.0 so that the app no longer depends on
compiler desugaring of default interface methods, which was silently breaking AC3 audio
playback on some builds. Older releases remain available from the GitHub releases page.

## Installing
SageTV MiniClient for Android is available on the [Google Play Store]("https://play.google.com/store/apps/details?id=jvl.sage.miniclient.android.tv.debug") and from the releases on this GitHub repository.  
If isntalling from releases then you'll need to know how to side load apps. 

## Features
* Runs like HD300 (ie, impersonates HD300)
* H264 content in MP4, MKV, and TS containers (hardware decoding)
* H265 (HEVC) content in MKV containers (hardware decoding)
* MPEG2 content in MPG and TS containers (hardware decoding on some platforms)
* AVI,FLV,WEBM formats as well
* Support for Subtitles/CC in .srt files
* Placeshifter Mode

## Limitations
* No support for DVD/Bluray Discs
* No Audio Pass-through for IJKPlayer
* No Embedded Subtitle/CC support
* No PIP

## Screenshots
![Menu](https://raw.githubusercontent.com/OpenSageTV/sagetv-miniclient/master/playstore/tv/gemstone_tv_menu.png)
