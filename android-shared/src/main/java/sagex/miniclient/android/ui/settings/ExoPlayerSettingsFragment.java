package sagex.miniclient.android.ui.settings;

import androidx.annotation.OptIn;
import androidx.media3.common.util.UnstableApi;

import static android.media.AudioFormat.ENCODING_INVALID;

import android.content.ContentResolver;
import android.os.Bundle;
import android.preference.Preference;
import android.preference.PreferenceFragment;
import android.text.Html;
import android.util.Pair;

import androidx.appcompat.app.AlertDialog;

import androidx.media3.common.MediaLibraryInfo;
import androidx.media3.decoder.ffmpeg.FfmpegLibrary;
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo;
import androidx.media3.exoplayer.mediacodec.MediaCodecUtil;
import androidx.media3.common.MimeTypes;
import androidx.media3.exoplayer.audio.AudioCapabilities;

import java.util.ArrayList;

import sagex.miniclient.android.R;
import sagex.miniclient.media.AudioCodec;
import sagex.miniclient.media.VideoCodec;

// Media3 marks most of the player API surface @UnstableApi. Opting in per file
// rather than module-wide, so a future Media3 bump still surfaces warnings on the
// classes that actually touch the unstable surface.
@OptIn(markerClass = UnstableApi.class)
public class ExoPlayerSettingsFragment extends PreferenceFragment
{
    @Override
    public void onCreate(Bundle savedInstanceState)
    {
        super.onCreate(savedInstanceState);
        addPreferencesFromResource(R.xml.exoplayer_prefs);

        final Preference exodecoders = findPreference("show_exo_decoders");
        exodecoders.setOnPreferenceClickListener(new Preference.OnPreferenceClickListener()
        {
            @Override
            public boolean onPreferenceClick(Preference preference)
            {
                showExoPlayerCodecInfo();
                return true;
            }

        });

        final Preference exoversion = findPreference("exoversion");
        exoversion.setSummary(MediaLibraryInfo.VERSION);
    }

    private void showExoPlayerCodecInfo()
    {
        AlertDialog.Builder builder = new AlertDialog.Builder(getActivity());
        builder.setTitle(R.string.exo_decoders);
        StringBuilder sb = new StringBuilder();
        MediaCodecInfo mediaCodecInfo;

        sb.append("<B>").append("Video Decoders").append("</B><br/>\n");

        VideoCodec [] videoCodecs = VideoCodec.values();

        for(int i = 0; i < videoCodecs.length; i++)
        {
            try
            {
                mediaCodecInfo = MediaCodecUtil.getDecoderInfo(videoCodecs[i].getAndroidMimeType(), false, false);
            }
            catch (Exception ex)
            {
                mediaCodecInfo = null;
            }

            if (mediaCodecInfo != null)
            {
                sb.append(videoCodecs[i].getName()).append(": ").append(mediaCodecInfo.name).append("<br/>\n");
            }
            else
            {
                sb.append(videoCodecs[i].getName()).append(": ").append("<i>Unsupported</i>").append("<br/>\n");
            }
        }

        AudioCodec [] audioCodecs = AudioCodec.values();
        boolean hardwareSupport = false;
        AudioCapabilities capabilities = AudioCapabilities.getCapabilities(getActivity());

        sb.append("<B>").append("Audio Decoders").append("</B><br/>\n");

        for(int i = 0; i < audioCodecs.length; i++)
        {
            try
            {
                mediaCodecInfo = MediaCodecUtil.getDecoderInfo(audioCodecs[i].getAndroidMimeType(), false, false);
                hardwareSupport = false;

                for(int j = 0; j < audioCodecs[i].getAndroidAudioEncodings().length; j++)
                {
                    if(capabilities.supportsEncoding(audioCodecs[i].getAndroidAudioEncodings()[j]))
                    {
                        hardwareSupport = true;
                    }
                }

            }
            catch (Exception ex)
            {
                mediaCodecInfo = null;
            }

            sb.append("<B>" + audioCodecs[i].getName() + ":</B> ");

            if (mediaCodecInfo != null)
            {
                sb.append(mediaCodecInfo.name );
            }
            else
            {
                if(FfmpegLibrary.isAvailable() && FfmpegLibrary.supportsFormat(audioCodecs[i].getAndroidMimeType()))
                {
                    sb.append("FFmpeg");
                }
                else
                {
                    sb.append("<i>Unsupported</i>");
                }

            }
            if(hardwareSupport)
            {
                sb.append("&nbsp;&nbsp;&nbsp;&nbsp;Passthrough: true");
            }
            sb.append("<br>\n");
        }

        if(!FfmpegLibrary.isAvailable())
        {
            sb.append("<B>").append("Audio Decoders (FFMPEG)").append("</B><br/>\n");
            sb.append("Library is not available");
        }

        builder.setMessage(Html.fromHtml(sb.toString()));
        builder.setCancelable(true);
        builder.show();
    }
}
