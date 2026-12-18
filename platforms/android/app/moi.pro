# SDL3 supplies its own consumer rules. These calls originate in moi's C host.
-keep,allowoptimization class org.moi.scheme.MoiActivity {
    native <methods>;
    public void publishViews(byte[]);
    public double systemPreference(int);
    public byte[] readHtml();
    public int systemAction(int,int,byte[],byte[]);
    public byte[] documentRequest(int,byte[],byte[],int);
    public void requestOrientation(int);
    public void systemBars(int);
    public void publishControls(int[],java.lang.String[]);
    public java.lang.String folderGrantResult();
    public java.lang.String takeSelectedTree();
    public void chooseDocumentFolder(boolean);
    public double[] textStops(java.lang.String,java.lang.String,int);
    public int[] renderText(java.lang.String,java.lang.String,int,int,int,boolean);
    public void tapFeedback();
}
-keep,allowoptimization class org.moi.scheme.MoiViews {
    native <methods>;
}
-keep,allowoptimization class org.moi.scheme.MoiMediaService {
    public static long call(android.app.Activity,int,byte[],double,double,double);
}
# The network worker loads this class by name and reads its result fields.
-keep,allowoptimization class org.moi.scheme.Network {
    public <init>(java.lang.String,java.lang.String,java.lang.String,byte[],int,int);
    boolean send(byte[],boolean);
    void receive();
    void close();
    int status;
    byte[] data;
    byte[] headers;
    java.lang.String error;
}
