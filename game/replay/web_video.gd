extends RefCounted
## An AVC track with one chunk, no B frames, and centisecond sample durations.
## WebCodecs supplies the AVC configuration and length-prefixed NAL units.
const SCRIPT := """
window.cartfulVideo = (() => {
    const bytes = (...values) => Uint8Array.from(values);
    const zeros = n => new Uint8Array(n);
    const str = s => bytes(...Array.from(s, c => c.charCodeAt(0)));
    const u16 = n => bytes(n >>> 8, n);
    const u32 = n => bytes(n >>> 24, n >>> 16, n >>> 8, n);
    const join = (...parts) => {
        const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
        let offset = 0;
        for (const p of parts) { out.set(p, offset); offset += p.length; }
        return out;
    };
    const box = (type, ...parts) => join(u32(8 + parts.reduce((n, p) => n + p.length, 0)), str(type), ...parts);
    const full = (type, flags, ...parts) => box(type, u32(flags), ...parts);
    const matrix = join(u32(65536), zeros(12), u32(65536), zeros(12), u32(0x40000000));
    const ftyp = box('ftyp', str('isom'), u32(512), str('isomiso2avc1mp41'));
    function mux(job) {
        const {width, height, chunks, config} = job;
        if (!config || !chunks.length || chunks.length !== job.durations.length) throw Error('Incomplete AVC track');
        const duration = job.durations.reduce((a, b) => a + b, 0);
        let timestamp = 0;
        const keys = [];
        chunks.forEach((chunk, i) => {
            if (chunk.timestamp !== timestamp * 10000) throw Error('Reordered AVC samples');
            timestamp += job.durations[i];
            if (chunk.key) keys.push(u32(i + 1));
        });
        if (!chunks[0].key) throw Error('Missing first keyframe');
        const avc1 = box('avc1', zeros(6), u16(1), zeros(16), u16(width), u16(height),
            u32(0x00480000), u32(0x00480000), zeros(4), u16(1), zeros(32), u16(24), u16(65535), box('avcC', config));
        const runs = [];
        for (const d of job.durations) {
            const last = runs[runs.length - 1];
            if (last && last[1] === d) last[0]++;
            else runs.push([1, d]);
        }
        const makeMovie = offset => {
            const stbl = box('stbl', full('stsd', 0, u32(1), avc1),
                full('stts', 0, u32(runs.length), ...runs.map(([count, d]) => join(u32(count), u32(d)))),
                full('stsc', 0, u32(1), u32(1), u32(chunks.length), u32(1)),
                full('stsz', 0, u32(0), u32(chunks.length), ...chunks.map(c => u32(c.data.length))),
                full('stco', 0, u32(1), u32(offset)), full('stss', 0, u32(keys.length), ...keys));
            const minf = box('minf', full('vmhd', 1, zeros(8)),
                box('dinf', full('dref', 0, u32(1), full('url ', 1))), stbl);
            const mdia = box('mdia', full('mdhd', 0, zeros(8), u32(100), u32(duration), u16(0x55c4), u16(0)),
                full('hdlr', 0, zeros(4), str('vide'), zeros(12), str('VideoHandler'), bytes(0)), minf);
            const trak = box('trak', full('tkhd', 7, zeros(8), u32(1), zeros(4), u32(duration), zeros(16),
                matrix, u32(width * 65536), u32(height * 65536)), mdia);
            return box('moov', full('mvhd', 0, zeros(8), u32(100), u32(duration), u32(65536), u16(256), zeros(10),
                matrix, zeros(24), u32(2)), trak);
        };
        const moov = makeMovie(ftyp.length + makeMovie(0).length + 8);
        return join(ftyp, moov, box('mdat', ...chunks.map(c => c.data)));
    }
    return {
        start(width, height) {
            const job = {width, height, state: 'starting', chunks: [], durations: [], timestamp: 0, encoder: null};
            (async () => {
                try {
                    const config = {codec: 'avc1.42001f', width, height, bitrate: 1500000, framerate: 12,
                        latencyMode: 'realtime', avc: {format: 'avc'}};
                    if (!window.VideoEncoder || !(await VideoEncoder.isConfigSupported(config)).supported) throw Error('AVC unavailable');
                    if (job.state !== 'starting') return;
                    job.encoder = new VideoEncoder({output(chunk, meta) {
                        if (meta.decoderConfig?.description) job.config = new Uint8Array(meta.decoderConfig.description);
                        const data = new Uint8Array(chunk.byteLength); chunk.copyTo(data);
                        job.chunks.push({data, timestamp: chunk.timestamp, key: chunk.type === 'key'});
                    }, error() { job.state = 'failed'; }});
                    job.encoder.configure(config);
                    job.state = 'ready';
                } catch (_) { job.state = 'failed'; }
            })();
            return job;
        },
        submit(job, base64, duration) {
            if (job.state !== 'ready') return false;
            try {
                const data = typeof Uint8Array.fromBase64 === 'function' ? Uint8Array.fromBase64(base64) : (() => {
                    const decoded = atob(base64), out = new Uint8Array(decoded.length);
                    for (let i = 0; i < decoded.length; i++) out[i] = decoded.charCodeAt(i);
                    return out;
                })();
                const frame = new VideoFrame(data, {format: 'RGBA', codedWidth: job.width, codedHeight: job.height,
                    timestamp: job.timestamp * 10000, duration: duration * 10000});
                try { job.encoder.encode(frame, {keyFrame: job.durations.length % 24 === 0}); }
                finally { frame.close(); }
                job.durations.push(duration); job.timestamp += duration;
                return true;
            } catch (_) { job.state = 'failed'; return false; }
        },
        finish(job) {
            job.state = 'finishing';
            job.encoder.flush().then(() => {
                if (job.state !== 'finishing') return;
                try {
                    const data = mux(job);
                    let encoded = '';
                    if (typeof data.toBase64 === 'function') encoded = data.toBase64();
                    else for (let i = 0; i < data.length; i += 32766) encoded += btoa(String.fromCharCode(...data.subarray(i, i + 32766)));
                    job.result = encoded; job.state = 'done';
                } catch (_) { job.state = 'failed'; }
                finally { if (job.encoder.state !== 'closed') job.encoder.close(); }
            }).catch(() => { job.state = 'failed'; });
        },
        cancel(job) {
            if (!job) return;
            job.state = 'cancelled';
            if (job.encoder && job.encoder.state !== 'closed') job.encoder.close();
            job.chunks = []; job.result = '';
        }
    };
})();
"""
