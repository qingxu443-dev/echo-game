# Third-Party Notices — tools/bibo_voice

本工具的 DSP 声学链路（PolyBLEP 抗混叠锯齿波 + 双 SVF 状态变量带通滤波器组、
字哈希选音高与口型、标点语气规则、tanh 软限幅）参考并适配自下列项目。
按其许可证要求，完整保留原始版权声明与许可全文。

---

## hakihakii/bibibobo

- 上游仓库：https://github.com/hakihakii/bibibobo
- 许可证：MIT
- 本项目使用方式：参考其 DSP 链路与"拟声语音"思路，在 Python 标准库内重新实现
  （`prosody.py` 负责声线谱与语气规则，`synth.py` 负责合成与 WAV 输出）。
  未直接复制上游源码文件。

### 原始许可全文

```text
MIT License

Copyright (c) 2026 hakihakii (Lumoswitch)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
