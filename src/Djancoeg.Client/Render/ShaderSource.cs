namespace Djancoeg.Client.Render;

/// <summary>
/// Our shaders are written as desktop GLSL 330. On Android (OpenGL ES 3.0) the same code compiles as
/// GLSL ES 300 once the version line is swapped and default precisions are declared.
/// </summary>
internal static class ShaderSource
{
    public static string Adapt(string glsl) => OperatingSystem.IsAndroid()
        ? glsl.Replace("#version 330", "#version 300 es\nprecision highp float;\nprecision highp int;", StringComparison.Ordinal)
        : glsl;
}
