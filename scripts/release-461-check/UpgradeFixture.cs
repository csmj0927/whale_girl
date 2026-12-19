using System;
using System.Net.Http;
using System.Net;
using System.Net.Http.Headers;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using System.Diagnostics;
public class UpgradeFixture : HttpMessageHandler {
    public static string Assets, Scratch, OldManifest;
    public static bool RangeSupported=true, Handoff;
    public static int Parts;
    public static string Prefix="https://github.com/whalegirl12/whale_girl/releases/";
    public static string FullName="whale-girl-4.6.1-setup.exe";
    static byte[] setup;
    public static void Capture(ProcessStartInfo info) {
        Handoff = info.FileName=="powershell.exe" && info.Arguments.Contains("apply.ps1") && info.Arguments.Contains(FullName);
    }
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage req,CancellationToken token) {
        string url=req.RequestUri.AbsoluteUri;
        var resp=new HttpResponseMessage(HttpStatusCode.OK);
        string source=Prefix+"download/windows-v4.6.1/";
        if (url==Prefix+"latest/download/release-manifest.json")
            resp.Content=new ByteArrayContent(File.ReadAllBytes(Path.Combine(Assets,"release-manifest.json")));
        else if (url=="https://raw.githubusercontent.com/whalegirl12/whale_girl/main/release-manifest.json")
            resp.Content=new ByteArrayContent(File.ReadAllBytes(OldManifest));
        else if (url==source+"SHA256SUMS.txt")
            resp.Content=new ByteArrayContent(File.ReadAllBytes(Path.Combine(Assets,"SHA256SUMS.txt")));
        else if (url==source+FullName) {
            setup ??= File.ReadAllBytes(Path.Combine(Assets,FullName));
            if (req.Headers.Range!=null && RangeSupported) {
                var range=System.Linq.Enumerable.First(req.Headers.Range.Ranges);
                int start=(int)range.From.Value,end=(int)(range.To ?? setup.Length-1);
                resp.StatusCode=HttpStatusCode.PartialContent;
                resp.Content=new ByteArrayContent(setup,start,end-start+1);
                resp.Content.Headers.ContentRange=new ContentRangeHeaderValue(start,end,setup.Length);
                Interlocked.Increment(ref Parts);
            } else resp.Content=new ByteArrayContent(setup);
        } else resp.StatusCode=HttpStatusCode.NotFound;
        return Task.FromResult(resp);
    }
}
