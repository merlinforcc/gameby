<#
2x2 品红抠图切片工具（将 #FF00FF 背景 2x2 图集切为 4 张无紫边透明 PNG）
用法：
  powershell -ExecutionPolicy Bypass -File tools/art/key_quad_sprites.ps1 -InFile <src.jpg> -OutDir <dir> -Names "a,b,c,d" [-MaxSize 320]
#>
param(
    [Parameter(Mandatory = $true)][string]$InFile,
    [Parameter(Mandatory = $true)][string]$OutDir,
    [Parameter(Mandatory = $true)][string]$Names,
    [int]$MaxSize = 360
)

$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class QuadKeyer {
    public static void SliceAndKey(string inPath, string outDir, string[] names, int maxSize) {
        Bitmap full = new Bitmap(inPath);
        int qw = full.Width / 2;
        int qh = full.Height / 2;
        int[,] origins = new int[,] { {0, 0}, {qw, 0}, {0, qh}, {qw, qh} };

        for (int idx = 0; idx < 4 && idx < names.Length; idx++) {
            string name = names[idx].Trim();
            if (string.IsNullOrEmpty(name)) continue;

            Bitmap src = new Bitmap(qw, qh, PixelFormat.Format32bppArgb);
            using (Graphics g = Graphics.FromImage(src)) {
                g.DrawImage(full, new Rectangle(0, 0, qw, qh), new Rectangle(origins[idx, 0], origins[idx, 1], qw, qh), GraphicsUnit.Pixel);
            }

            BitmapData bd = src.LockBits(new Rectangle(0, 0, qw, qh), ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
            int stride = bd.Stride;
            byte[] px = new byte[stride * qh];
            Marshal.Copy(bd.Scan0, px, 0, px.Length);

            float[] alpha = new float[qw * qh];
            for (int y = 0; y < qh; y++) {
                for (int x = 0; x < qw; x++) {
                    int i = y * stride + x * 4;
                    float b = px[i], gg = px[i + 1], r = px[i + 2];
                    float mag = Math.Min(r, b) - gg - Math.Abs(r - b) * 0.45f;
                    float k = (mag - 55f) / (155f - 55f);
                    if (k < 0f) k = 0f; if (k > 1f) k = 1f;
                    alpha[y * qw + x] = 1f - k;
                }
            }
            // 1px 温和腐蚀去边
            float[] er = (float[])alpha.Clone();
            for (int y = 1; y < qh - 1; y++) {
                for (int x = 1; x < qw - 1; x++) {
                    float m = alpha[y * qw + x];
                    m = Math.Min(m, alpha[y * qw + x - 1]); m = Math.Min(m, alpha[y * qw + x + 1]);
                    m = Math.Min(m, alpha[(y - 1) * qw + x]); m = Math.Min(m, alpha[(y + 1) * qw + x]);
                    er[y * qw + x] = alpha[y * qw + x] * 0.45f + m * 0.55f;
                }
            }
            alpha = er;

            int minX = qw, minY = qh, maxX = -1, maxY = -1;
            for (int y = 0; y < qh; y++) {
                for (int x = 0; x < qw; x++) {
                    int i = y * stride + x * 4;
                    float a = alpha[y * qw + x];
                    if (a < 0.04f) { px[i] = 0; px[i + 1] = 0; px[i + 2] = 0; px[i + 3] = 0; continue; }
                    float b = px[i], gg = px[i + 1], r = px[i + 2];
                    float inv = 1f - a;
                    r = (r - inv * 255f) / a; b = (b - inv * 255f) / a; gg = gg / a;
                    float spill = Math.Min(r, b) - gg;
                    if (spill > 0f) {
                        r -= spill * 0.98f;
                        b -= spill * 0.98f;
                    }
                    px[i] = (byte)Math.Max(0, Math.Min(255, b));
                    px[i + 1] = (byte)Math.Max(0, Math.Min(255, gg));
                    px[i + 2] = (byte)Math.Max(0, Math.Min(255, r));
                    px[i + 3] = (byte)Math.Max(0, Math.Min(255, a * 255f));
                    if (a > 0.35f) {
                        if (x < minX) minX = x; if (x > maxX) maxX = x;
                        if (y < minY) minY = y; if (y > maxY) maxY = y;
                    }
                }
            }
            Marshal.Copy(px, 0, bd.Scan0, px.Length);
            src.UnlockBits(bd);

            if (maxX <= minX || maxY <= minY) { src.Dispose(); continue; }
            int pad = 4;
            int cx0 = Math.Max(0, minX - pad), cy0 = Math.Max(0, minY - pad);
            int cw = Math.Min(qw - cx0, maxX - cx0 + 1 + pad);
            int ch = Math.Min(qh - cy0, maxY - cy0 + 1 + pad);

            int dw = cw, dh = ch;
            if (maxSize > 0 && Math.Max(cw, ch) > maxSize) {
                float sc = (float)maxSize / Math.Max(cw, ch);
                dw = Math.Max(1, (int)Math.Round(cw * sc));
                dh = Math.Max(1, (int)Math.Round(ch * sc));
            }
            Bitmap dst = new Bitmap(dw, dh, PixelFormat.Format32bppArgb);
            using (Graphics g = Graphics.FromImage(dst)) {
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.SmoothingMode = SmoothingMode.HighQuality;
                g.DrawImage(src, new Rectangle(0, 0, dw, dh), new Rectangle(cx0, cy0, cw, ch), GraphicsUnit.Pixel);
            }
            string outPath = System.IO.Path.Combine(outDir, name + ".png");
            dst.Save(outPath, ImageFormat.Png);
            Console.WriteLine(string.Format("Keyed {0}.png ({1}x{2})", name, dw, dh));
            dst.Dispose(); src.Dispose();
        }
        full.Dispose();
    }
}
"@

$nameArr = $Names.Split(",")
[QuadKeyer]::SliceAndKey($InFile, $OutDir, $nameArr, $MaxSize)
