@{
    # 这里记录需要在新机器上恢复的 PowerShell 模块。
    # 原生命令行工具请放到 manifests/native-tools.json。
    Modules = @(
        @{
            # PSReadLine 提供命令行编辑、历史记录、补全和预测建议。
            Name = 'PSReadLine'
            Version = '2.4.5'
            Repository = 'PSGallery'
        }
    )
}
