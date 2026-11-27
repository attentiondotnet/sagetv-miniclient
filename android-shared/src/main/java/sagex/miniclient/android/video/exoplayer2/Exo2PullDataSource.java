package sagex.miniclient.android.video.exoplayer2;

import androidx.annotation.OptIn;
import androidx.media3.common.util.UnstableApi;

import android.net.Uri;

import androidx.media3.common.C;
import androidx.media3.common.PlaybackException;
import androidx.media3.datasource.DataSource;
import androidx.media3.datasource.DataSourceException;
import androidx.media3.datasource.DataSpec;
import androidx.media3.datasource.TransferListener;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.io.IOException;
import java.nio.channels.ScatteringByteChannel;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import sagex.miniclient.net.BufferedPullDataSource;
import sagex.miniclient.net.HasClose;


// Media3 marks most of the player API surface @UnstableApi. Opting in per file
// rather than module-wide, so a future Media3 bump still surfaces warnings on the
// classes that actually touch the unstable surface.
@OptIn(markerClass = UnstableApi.class)
public class Exo2PullDataSource implements DataSource, HasClose
{
    static final Logger log = LoggerFactory.getLogger(Exo2PullDataSource.class);
    private String host = null;
    BufferedPullDataSource dataSource = null;
    private long startPos;
    private Uri uri;

    public Exo2PullDataSource(String host)
    {
        this.host=host;
    }
    
    
    @Override
    public void addTransferListener(TransferListener transferListener)
    {
    
    }
    
    @Override
    public long open(DataSpec dataSpec) throws IOException
    {
        dataSource = new BufferedPullDataSource(host);
        this.uri = dataSpec.uri;
        long size = dataSource.open(dataSpec.uri.toString());
        this.startPos = dataSpec.position;
        log.debug("Open: Offset: {}, Requested Length: {}, Size: {}", startPos, dataSpec.length, size);

        if(dataSpec.position == size)
        {
            log.debug("END OF INPUT");
            return C.RESULT_END_OF_INPUT;
        }
        else if(dataSpec.position > size)
        {
            log.debug("IO_READ_POSITION_OUT_OF_RANGE");
            DataSourceException ds = new DataSourceException(PlaybackException.ERROR_CODE_IO_READ_POSITION_OUT_OF_RANGE);
            throw ds;
        }

        return size;
    }

    @Override
    public void close() throws IOException
    {
        if (dataSource != null)
        {
            dataSource.close();
        }
    }

    @Override
    public int read(byte[] buffer, int offset, int readLength) throws IOException
    {

        //log.debug("Byte buffer length: {}, Offset {}, readLength {}", buffer.length, offset, readLength);

        try
        {
            if (dataSource == null)
            {
                //log.debug("DATA SOURCE IS NULL");
                return 0;
            }
            int bytes = dataSource.read(startPos, buffer, offset, readLength);

            if (bytes == -1)
            {
                //log.debug("DATA SOURCE RETURNED -1");
                return -1;
            }
            startPos += bytes;
            return bytes;
        }
        catch(Exception ex)
        {
            log.debug("Data source read error: " + ex.getMessage());
            throw ex;
        }
    }

    @Override
    public Uri getUri() {
        return uri;
    }
    
    @Override
    public Map<String, List<String>> getResponseHeaders()
    {
        return new HashMap<String, List<String>>();
    }


//    @Override
//    public Map<String, List<String>> getResponseHeaders() {
//        return Collections.emptyMap();
//    }
//
//    @Override
//    public void addTransferListener(TransferListener transferListener) {
//    }
}
