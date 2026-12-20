#include <gst/gst.h>

G_LOCK_DEFINE_STATIC(lk);
static GstPad *vpad, *apad;
static gulong vid, aid;
static gboolean v_ok, a_ok;

static GstPadProbeReturn sync_cb(GstPad *pad, GstPadProbeInfo *info, gpointer u) {
  GstPadProbeReturn ret = GST_PAD_PROBE_OK;
  G_LOCK(lk);
  if (pad == vpad) v_ok = TRUE;
  if (pad == apad) a_ok = TRUE;
  if (v_ok && a_ok) {
    if (pad == vpad && aid) { gst_pad_remove_probe(apad, aid); aid = 0; }
    if (pad == apad && vid) { gst_pad_remove_probe(vpad, vid); vid = 0; }
    if (pad == vpad) vid = 0;
    if (pad == apad) aid = 0;
    ret = GST_PAD_PROBE_REMOVE;
  }
  G_UNLOCK(lk);
  return ret;
}

static gboolean bus_cb(GstBus *b, GstMessage *m, gpointer loop) {
  if (GST_MESSAGE_TYPE(m) == GST_MESSAGE_ERROR) {
    GError *e = NULL; gchar *dbg = NULL;
    gst_message_parse_error(m, &e, &dbg);
    g_printerr("GST ERR: %s (%s)\n", e->message, dbg ? dbg : "");
    g_main_loop_quit((GMainLoop *)loop);
  }
  return TRUE;
}

int main(int argc, char *argv[]) {
  gst_init(&argc, &argv);
  GError *err = NULL;
  GstElement *p = gst_parse_launch(
    "mpegtsmux name=mux ! srtsink uri=srt://127.0.0.1:8890?mode=caller streamid=publish:airplay "
    "udpsrc port=5004 buffer-size=2097152 do-timestamp=true "
    "caps=\"application/x-rtp,media=video,clock-rate=90000,encoding-name=H264,payload=96\" "
    "! rtph264depay ! h264parse ! avdec_h264 "
    "! videoconvert ! videoscale add-borders=true ! videorate "
    "! video/x-raw,format=I420,width=1280,height=720,pixel-aspect-ratio=1/1,framerate=30/1,colorimetry=bt709 "
    "! v4l2h264enc extra-controls=\"controls,repeat_sequence_header=1,h264_i_frame_period=30,video_bitrate=2500000;\" "
    "! video/x-h264,level=(string)4 "
    "! h264parse name=vp config-interval=-1 ! video/x-h264,stream-format=byte-stream ! queue ! mux. "
    "audiomixer name=amix latency=100000000 ! audioconvert ! audioresample "
    "! audio/x-raw,rate=48000,channels=2 ! opusenc name=ae bitrate=96000 ! queue ! mux. "
    "audiotestsrc wave=silence is-live=true ! audio/x-raw,format=S16LE,rate=48000,channels=2 ! queue ! amix. "
    "udpsrc port=5006 do-timestamp=true "
    "caps=\"application/x-rtp,media=audio,clock-rate=48000,encoding-name=L16,channels=2,payload=97\" "
    "! rtpL16depay ! audioconvert ! queue ! amix.", &err);
  if (!p || err) { g_printerr("ERR: %s\n", err ? err->message : "null"); return 1; }
  vpad = gst_element_get_static_pad(gst_bin_get_by_name(GST_BIN(p), "vp"), "src");
  apad = gst_element_get_static_pad(gst_bin_get_by_name(GST_BIN(p), "ae"), "src");
  vid = gst_pad_add_probe(vpad, GST_PAD_PROBE_TYPE_BLOCK | GST_PAD_PROBE_TYPE_BUFFER, sync_cb, NULL, NULL);
  aid = gst_pad_add_probe(apad, GST_PAD_PROBE_TYPE_BLOCK | GST_PAD_PROBE_TYPE_BUFFER, sync_cb, NULL, NULL);
  GMainLoop *loop = g_main_loop_new(NULL, FALSE);
  gst_bus_add_watch(gst_element_get_bus(p), bus_cb, loop);
  gst_element_set_state(p, GST_STATE_PLAYING);
  g_main_loop_run(loop);
  return 1;
}
