# Dotfiles

系统级软件 + 部署配置。

> 配置仓库 clone 到 `~/.dotfiles`。
>
> 前提：科学网络环境；用户名：`ricardo`。

## 步骤

### 手动安装 Homebrew

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
eval "$(/opt/homebrew/bin/brew shellenv)"
```

### 手动安装 git 和 mise

```bash
brew install git mise
```

### 拉取配置仓库

```bash
git clone https://github.com/RicardoRyn/dotfiles_test.git ~/.dotfiles
```

### 设置 GitHub token

不设的话，第三方 tap 会被限流。
先在浏览器打开 `github.com` → `Settings` → `Developer settings` → `Personal access tokens`，生成一个**不需要勾选任何权限**的 token，复制它，然后：

```bash
echo 'export GITHUB_TOKEN=ghp_刚才复制的token' >>~/.bashrc.env
source ~/.bashrc.env
```

### （可选）安装 Throne

```bash
brew install --cask throneproj/tap/throne
```

### 预览/执行

```bash
cd ~/.dotfiles
mise trust

mise bootstrap --dry-run
mise bootstrap
```

完成后**开启新终端**，登录 shell 变成 brew 的 bash 。

## 额外工作

1. **（可选）throne**（如果装了）：打开 → 导入订阅 → 开 **TUN**
2. **karabiner**：系统设置里允许它的驱动扩展（可能要重启）
3. **squirrel**：注销再登录 → 输入法菜单里点「重新部署」
4. **tailscale**：批准系统扩展 → 登录
5. **hammerspoon / Rift**：给辅助功能权限；Rift 还要开「显示器具有单独的空间」
6. **ssh key**：把 `id_rsa`、`id_rsa.pub`、`allowed_signers` 拷进 `~/.ssh`（否则 jj/git 签名会失败）
7. **pi**：登录 provider（magpie）
8. **neovim**：安装 neovim 配置及 nvim_dev 插件
9. **gh**：`gh auth` 登录 Github 命令行

## 修改配置

```bash
mise dot apply # 重新部署配置
brew upgrade   # 日常升级软件
```
