package com.sarifb.sdlmin;

public final class MainActivity extends org.libsdl.app.SDLActivity {
    @Override
    protected String[] getLibraries() {
        // SDL and the sample are linked into a single libmain.so.
        return new String[] { "main" };
    }
}
