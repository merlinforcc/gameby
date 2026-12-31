<#
城池原画抠图 + 尺寸测量工具（仓库自包含，仅依赖 Windows 自带 .NET System.Drawing）
================================================================================
用法：
  powershell -ExecutionPolicy Bypass -File tools/art/key_castle_art.ps1 -InDir <原画目录> [-OutDir game/assets/hd/castles]

输入：tier1..tier4.(png|jpg)，纯品红 #FF00FF 背景的等距城池原画
输出：
  game/assets/hd/castles/castle_tier{N}.png  （透明背景、裁边、去品红溢色）
  控制台打印每张图的外墙菱形 W/E/S 角点与估算中心（图像像素），用于填写 game/data/castle_art.json
#>
param(
    [Parameter(Mandatory = $true)][string]$InDir,
    [string]$OutDir = ""
)

$ErrorActionPreference = "Stop"
$repo = Resolve-Path (Join-Path $PSScriptRoot "..\..")
if ($OutDir -eq "") { $OutDir = Join-Path $repo "game\assets\hd\castles" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class CastleKeyer {
    // 返回: [minX, minY, maxX, maxY, wX, wY, eX, eY, sX, sY]（裁边后坐标）
    public static int[] Key(string inPath, string outPath, int margin) {
        Bitmap src0 = new Bitmap(inPath);
        int w = src0.Width, h = src0.Height;
        Bitmap src = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(src)) { g.DrawImage(src0, 0, 0, w, h); }
        src0.Dispose();

        BitmapData bd = src.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        int stride = bd.Stride;
        byte[] px = new byte[stride * h];
        Marshal.Copy(bd.Scan0, px, 0, px.Length);

        float[] alpha = new float[w * h];
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                int i = y * stride + x * 4;
                float b = px[i], gg = px[i + 1], r = px[i + 2];
                // 品红度：R、B 都高且 G 低，且 R≈B
                float mag = Math.Min(r, b) - gg - Math.Abs(r - b) * 0.5f;
                float k = (mag - 70f) / (170f - 70f);
                if (k < 0f) k = 0f; if (k > 1f) k = 1f;
                alpha[y * w + x] = 1f - k;
            }
        }
        // 1px 腐蚀：去掉边缘残留品红描边
        float[] er = (float[])alpha.Clone();
        for (int y = 1; y < h - 1; y++) {
            for (int x = 1; x < w - 1; x++) {
                float m = alpha[y * w + x];
                m = Math.Min(m, alpha[y * w + x - 1]); m = Math.Min(m, alpha[y * w + x + 1]);
                m = Math.Min(m, alpha[(y - 1) * w + x]); m = Math.Min(m, alpha[(y + 1) * w + x]);
                er[y * w + x] = (alpha[y * w + x] + m) * 0.5f;
            }
        }
        alpha = er;

        int minX = w, minY = h, maxX = -1, maxY = -1;
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                int i = y * stride + x * 4;
                float a = alpha[y * w + x];
                float b = px[i], gg = px[i + 1], r = px[i + 2];
                if (a < 0.02f) { px[i] = 0; px[i + 1] = 0; px[i + 2] = 0; px[i + 3] = 0; continue; }
                // 反混合：P = a*C + (1-a)*M  ->  C = (P - (1-a)*M)/a, M = (255,0,255)
                float inv = 1f - a;
                r = (r - inv * 255f) / a; b = (b - inv * 255f) / a; gg = gg / a;
                // 去品红溢色（完全消除城墙底边残留紫红边）
                float spill = Math.Min(r, b) - gg;
                if (spill > 0f) {
                    r -= spill * 0.96f;
                    b -= spill * 0.96f;
                    if (a < 0.85f) {
                        // 半透明外缘进一步压暗到石基暖灰
                        float gray = gg * 0.88f;
                        r = gray; gg = gray * 0.96f; b = gray * 0.86f;
                    }
                }
                px[i] = (byte)Math.Max(0, Math.Min(255, b));
                px[i + 1] = (byte)Math.Max(0, Math.Min(255, gg));
                px[i + 2] = (byte)Math.Max(0, Math.Min(255, r));
                px[i + 3] = (byte)Math.Max(0, Math.Min(255, a * 255f));
                if (a > 0.5f) {
                    if (x < minX) minX = x; if (x > maxX) maxX = x;
                    if (y < minY) minY = y; if (y > maxY) maxY = y;
                }
            }
        }
        Marshal.Copy(px, 0, bd.Scan0, px.Length);
        src.UnlockBits(bd);

        // 角点：最左/最右不透明像素（取其所在行的中位）、最下不透明像素
        int wX = w, wY = 0, eX = -1, eY = 0, sX = 0, sY = -1;
        int wCnt = 0, eCnt = 0, sCnt = 0; long wSum = 0, eSum = 0, sSum = 0;
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
            if (alpha[y * w + x] <= 0.5f) continue;
            if (x < wX) { wX = x; wSum = 0; wCnt = 0; }
            if (x == wX) { wSum += y; wCnt++; }
            if (x > eX) { eX = x; eSum = 0; eCnt = 0; }
            if (x == eX) { eSum += y; eCnt++; }
            if (y > sY) { sY = y; sSum = 0; sCnt = 0; }
            if (y == sY) { sSum += x; sCnt++; }
        }
        wY = (int)(wSum / Math.Max(1, wCnt)); eY = (int)(eSum / Math.Max(1, eCnt)); sX = (int)(sSum / Math.Max(1, sCnt));

        int cx0 = Math.Max(0, minX - margin), cy0 = Math.Max(0, minY - margin);
        int cx1 = Math.Min(w - 1, maxX + margin), cy1 = Math.Min(h - 1, maxY + margin);
        Rectangle crop = new Rectangle(cx0, cy0, cx1 - cx0 + 1, cy1 - cy0 + 1);
        Bitmap outBmp = src.Clone(crop, PixelFormat.Format32bppArgb);
        outBmp.Save(outPath, ImageFormat.Png);
        outBmp.Dispose(); src.Dispose();
        return new int[] { crop.Width, crop.Height, wX - cx0, wY - cy0, eX - cx0, eY - cy0, sX - cx0, sY - cy0, w, h };
    }
}
"@

foreach ($n in 1..4) {
    $f = Get-ChildItem -Path $InDir -File | Where-Object { $_.BaseName -eq "tier$n" } | Select-Object -First 1
    if (-not $f) { Write-Host "tier$n : MISSING"; continue }
    $out = Join-Path $OutDir "castle_tier$n.png"
    $r = [CastleKeyer]::Key($f.FullName, $out, 6)
    Write-Host ("tier{0}: src={1}x{2} -> out={3}x{4} | W=({5},{6}) E=({7},{8}) S=({9},{10})" -f $n, $r[8], $r[9], $r[0], $r[1], $r[2], $r[3], $r[4], $r[5], $r[6], $r[7])
}
