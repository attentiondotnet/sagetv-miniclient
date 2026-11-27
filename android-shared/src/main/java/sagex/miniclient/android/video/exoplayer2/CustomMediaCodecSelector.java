package sagex.miniclient.android.video.exoplayer2;

import androidx.annotation.OptIn;
import androidx.media3.common.util.UnstableApi;


import androidx.media3.exoplayer.mediacodec.MediaCodecInfo;
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector;
import androidx.media3.exoplayer.mediacodec.MediaCodecUtil;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import sagex.miniclient.util.VerboseLogging;

import java.util.List;

// Media3 marks most of the player API surface @UnstableApi. Opting in per file
// rather than module-wide, so a future Media3 bump still surfaces warnings on the
// classes that actually touch the unstable surface.
@OptIn(markerClass = UnstableApi.class)
public class CustomMediaCodecSelector implements MediaCodecSelector
{
    protected final Logger log = LoggerFactory.getLogger(this.getClass());
    

    
    @Override
    public List<MediaCodecInfo> getDecoderInfos(String mimeType, boolean requiresSecureDecoder, boolean requiresTunnelingDecoder) throws MediaCodecUtil.DecoderQueryException
    {
        //List<MediaCodecInfo> codecs = MediaCodecSelector.DEFAULT.getDecoderInfos(mimeType, requiresSecureDecoder);
        List<MediaCodecInfo> codecs =  MediaCodecSelector.DEFAULT.getDecoderInfos(mimeType, requiresSecureDecoder, requiresTunnelingDecoder);
            
                log.debug("JVL - getDecoderInfos called MimeType={} ", mimeType);
        for(int i = 0; i < codecs.size(); i++)
        {
            log.debug("JVL - DecoderIndex {}, Decoder Name = {}", i, codecs.get(i).name);
        }
    
        return codecs;
    }
       /*
    @Nullable
    @Override

    public MediaCodecInfo getPassthroughDecoderInfo() throws MediaCodecUtil.DecoderQueryException
    {
        MediaCodecInfo codec = MediaCodecSelector.DEFAULT.getPassthroughDecoderInfo();
    
        log.debug("JVL - getPassthroughDecoderInfo called Decoder Name={} ", codec.name);
        
        return codec;
    }

     */
}
