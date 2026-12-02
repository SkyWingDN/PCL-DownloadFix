<#
    Patch J：显示版本号替换（2.99.0.x → 2.99.0.2）
    ------------------------------------------------
    本项目发布的修复版统一使用 2.99.0.2 作为显示版本号（关于页、日志、User-Agent、崩溃报告等）。
    这里只替换程序内用于“显示”的版本字符串（PCL 的 ModBase.VersionBaseName 及其派生文本），
    不修改程序集版本（AssemblyVersion / AssemblyFileVersion），也不修改 VersionCode（413 / 415）：
    - 程序集版本保持不变，可避免 WPF BAML 资源中对自身程序集的版本引用不匹配；
    - VersionCode 保持不变，可避免 PCL 的版本/更新相关判断出现意外行为。
#>

<#
.SYNOPSIS
    把 PCL 程序集中所有“显示版本名”字符串从旧版本号替换为新版本号。

.DESCRIPTION
    遍历模块内全部类型（含嵌套类型）的全部方法体，对 IL 中 ldstr 指令的操作数做字符串替换。
    只处理包含旧版本号的字符串；其它字符串与程序集元数据保持不变。

.PARAMETER Module
    已经由 Mono.Cecil 读取的 PCL 主模块（Mono.Cecil.ModuleDefinition）。

.PARAMETER OldVersion
    要被替换的旧显示版本号，例如 2.99.0.0 或 2.99.0.1。

.PARAMETER NewVersion
    新的显示版本号，本项目的发布版本为 2.99.0.2。

.PARAMETER ExpectedCount
    期望被替换的字符串数量；默认 9（官方 413 / 415 均为 9 处）。数量不符时抛错，用于完整性校验。

.NOTES
    该函数不是幂等的：已替换过的文件再次运行会因找不到旧版本号而抛错（由计数检查保证）。
#>
function Add-PclVersionNameFix {
    param(
        [Parameter(Mandatory = $true)][Mono.Cecil.ModuleDefinition]$Module,
        [Parameter(Mandatory = $true)][string]$OldVersion,
        [Parameter(Mandatory = $true)][string]$NewVersion,
        [Parameter(Mandatory = $false)][int]$ExpectedCount = 9
    )

    $count = 0
    foreach ($type in $Module.GetTypes()) {
        foreach ($method in $type.Methods) {
            if (-not $method.HasBody) { continue }
            foreach ($ins in $method.Body.Instructions) {
                if ($ins.OpCode.Code -ne [Mono.Cecil.Cil.Code]::Ldstr) { continue }
                $text = [string]$ins.Operand
                if (-not $text.Contains($OldVersion)) { continue }
                $ins.Operand = $text.Replace($OldVersion, $NewVersion)
                $count++
            }
        }
    }
    if ($count -eq 0) {
        throw ('Patch J: 未找到版本号字符串 ' + $OldVersion + '（该文件可能已应用过本补丁）')
    }
    if ($ExpectedCount -gt 0 -and $count -ne $ExpectedCount) {
        throw ('Patch J: 版本号字符串数量不符，期望 ' + $ExpectedCount + ' 处，实际 ' + $count + ' 处')
    }
    Write-Output ('Patch J done (display version ' + $OldVersion + ' -> ' + $NewVersion + ', ' + $count + ' strings)')
}
