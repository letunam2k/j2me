package anpi;
import javax.microedition.midlet.MIDlet;
import javax.microedition.lcdui.*;
import javax.microedition.rms.RecordStore;

public final class KeyProbe extends MIDlet {
    private Probe canvas;
    public void startApp() {
        if (canvas == null) canvas = new Probe();
        Display.getDisplay(this).setCurrent(canvas);
    }
    public void pauseApp() {}
    public void destroyApp(boolean unconditional) {}
    static final class Probe extends Canvas {
        int code, repeats, counter;
        String event = "READY";
        int color = 0x164945;
        Probe() { counter = record(false); }
        int record(boolean increment) {
            try {
                RecordStore store = RecordStore.openRecordStore("probe", true);
                try {
                    int value = store.getNumRecords() == 0 ? 0 : store.getRecord(1)[0] & 255;
                    if (increment) {
                        value = (value + 1) & 255;
                        byte[] bytes = {(byte)value};
                        if (store.getNumRecords() == 0) store.addRecord(bytes, 0, 1);
                        else store.setRecord(1, bytes, 0, 1);
                    }
                    return value;
                } finally { store.closeRecordStore(); }
            } catch (Exception error) { return -1; }
        }
        protected void keyPressed(int key) {
            code = key; event = "PRESS"; repeats = 0; color = 0x254da1;
            if (getGameAction(key) == FIRE) counter = record(true);
            repaint();
        }
        protected void keyReleased(int key) {
            code = key; event = "RELEASE"; color = 0x973c35; repaint();
        }
        protected void keyRepeated(int key) {
            code = key; event = "REPEAT"; repeats++; repaint();
        }
        protected void paint(Graphics g) {
            g.setColor(color); g.fillRect(0, 0, getWidth(), getHeight());
            // The headless check samples this pixel to verify the value read back from RMS.
            for (int bit = 0; bit < 8; bit++) {
                g.setColor((counter & (1 << bit)) != 0 ? 0xffffff : 0);
                g.fillRect(bit, 0, 1, 1);
            }
            g.setColor(0xffffff);
            g.drawString("ANPI / KEY PROBE", 12, 14, Graphics.TOP | Graphics.LEFT);
            g.drawString(event, 12, 50, Graphics.TOP | Graphics.LEFT);
            g.drawString("Key " + code, 12, 80, Graphics.TOP | Graphics.LEFT);
            g.drawString("Repeats " + repeats, 12, 106, Graphics.TOP | Graphics.LEFT);
            g.drawString("RMS " + counter, 12, 132, Graphics.TOP | Graphics.LEFT);
            g.drawString("OK / FIRE to save", 12, 174, Graphics.TOP | Graphics.LEFT);
        }
    }
}
