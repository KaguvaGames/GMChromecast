/// A small remote control: the devices, text to the TV, a film and the volume. It asks the TV only for what it can do.
#macro REMOTE_FILM "https://download.blender.org/peach/bigbuckbunny_movies/BigBuckBunny_320x180.mp4"
answered = function(_r) { if (instance_exists(obj_tv_app)) obj_tv_app.note(_r.success ? "ok" : _r.error); };
counter = 0;
