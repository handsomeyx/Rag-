# Ragent 项目环境迁移清单

## 一、系统扫描结果

### 1.1 项目位置分析
| 位置 | 路径 | 说明 |
|------|------|------|
| 项目主目录 | `D:\桌面\Ragent\ragent-main` | 已在D盘 |
| 前端依赖 | `D:\桌面\Ragent\ragent-main\frontend\node_modules` | 约225MB，已在D盘 |
| Maven本地仓库 | `C:\Users\杨鑫\.m2` | 约834MB，需要迁移 |
| Node.js缓存 | `D:\nodejs\node_cache` | 已在D盘 |
| Node.js全局模块 | `D:\nodejs\node_global\node_modules` | 已在D盘 |

### 1.2 磁盘空间情况
| 盘符 | 已用空间 | 空闲空间 | 总容量 |
|------|----------|----------|--------|
| C盘 | 199.55 GB | 0.46 GB | 200 GB |
| D盘 | 222.92 GB | 51.8 GB | 274.71 GB |

### 1.3 C盘Maven仓库详情
- **路径**：`C:\Users\杨鑫\.m2`
- **文件数量**：12,331个
- **总大小**：约834 MB
- **包含内容**：Maven依赖JAR包、本地项目快照、插件等

## 二、需要迁移的内容

### 2.1 核心迁移项
| 序号 | 源路径 | 目标路径 | 预计大小 | 优先级 |
|------|--------|----------|----------|--------|
| 1 | `C:\Users\杨鑫\.m2` | `D:\MavenRepository` | ~834 MB | 高 |

### 2.2 无需迁移的内容
| 路径 | 说明 | 不迁移原因 |
|------|------|------------|
| `D:\桌面\Ragent\ragent-main` | 项目主目录 | 已在D盘 |
| `D:\nodejs\node_cache` | Node.js缓存 | 已在D盘 |
| `D:\nodejs\node_global` | Node.js全局模块 | 已在D盘 |

## 三、配置文件路径分析

### 3.1 后端配置文件 (`application.yaml`)
```yaml
# 数据库配置 - 使用localhost，无需修改
spring:
  datasource:
    url: jdbc:mysql://127.0.0.1:3306/ragent

# Redis配置 - 使用localhost，无需修改
  data:
    redis:
      host: 127.0.0.1
      port: 6379

# Milvus配置 - 使用localhost，无需修改
milvus:
  uri: http://localhost:19530

# 对象存储配置 - 使用localhost，无需修改
rustfs:
  url: http://localhost:9000
```

**结论**：所有配置均使用localhost/127.0.0.1，不涉及绝对路径，无需修改。

### 3.2 前端配置文件 (`.env`)
```
VITE_API_BASE_URL=http://localhost:9090/api/ragent
VITE_APP_NAME=Ragent 智能问答
```

**结论**：配置使用localhost，不涉及绝对路径，无需修改。

### 3.3 Docker Compose配置
- Milvus、RustFS等服务通过localhost访问
- 数据卷使用Docker volumes，不涉及主机路径
- 无需迁移

## 四、迁移执行计划

### 4.1 迁移步骤
1. 创建目标目录 `D:\MavenRepository`
2. 复制 `.m2` 仓库内容到目标目录
3. 创建Maven配置文件指向新仓库位置
4. 更新环境变量（或创建Maven启动脚本）
5. 验证Maven能正常下载依赖
6. 删除C盘原仓库释放空间

### 4.2 风险评估
| 风险项 | 级别 | 应对措施 |
|--------|------|----------|
| 迁移失败导致Maven不可用 | 中 | 保留原目录，迁移失败可回滚 |
| 迁移后依赖下载问题 | 低 | Maven会自动从中央仓库下载缺失依赖 |
| C盘空间释放不彻底 | 低 | 手动确认删除 |

## 五、迁移执行记录

### 5.1 迁移时间
- 开始时间：2026-04-08 11:12
- 完成时间：待执行

### 5.2 实际迁移内容
| 源路径 | 目标路径 | 状态 | 备注 |
|--------|----------|------|------|
| `C:\Users\杨鑫\.m2` | `D:\MavenRepository` | 部分完成 | 目录已创建，复制受限 |

### 5.3 手动迁移步骤

由于沙盒权限限制，需要手动执行以下步骤：

#### 步骤1：复制Maven仓库到D盘
```powershell
# 以管理员身份运行PowerShell，执行：
Copy-Item -Path "C:\Users\杨鑫\.m2" -Destination "D:\" -Recurse -Force
# 或使用以下命令（复制到指定目录）：
xcopy "C:\Users\杨鑫\.m2" "D:\MavenRepository\" /E /I /Y
```

#### 步骤2：验证复制成功
```powershell
# 检查D盘仓库大小（应该接近834MB）
(Get-ChildItem "D:\MavenRepository" -Recurse -File | Measure-Object -Property Length -Sum).Sum / 1MB
```

#### 步骤3：编译项目（使用指定配置文件）
```powershell
cd "D:\桌面\Ragent\ragent-main"
.\mvnw.cmd clean install -DskipTests -s MavenSettings.xml
```

#### 步骤4：清理C盘原仓库（确认迁移成功后再执行）
```powershell
# 确认Maven正常工作后，再执行删除
Remove-Item -Path "C:\Users\杨鑫\.m2" -Recurse -Force
```

## 六、验证清单

### 6.1 迁移后验证
- [ ] Maven能正常识别本地仓库
- [ ] Maven能正常编译项目
- [ ] 前端npm install能正常工作
- [ ] C盘原目录已删除
- [ ] C盘空间已释放

### 6.2 功能验证
- [ ] 后端服务能正常启动
- [ ] 前端开发服务器能正常启动
- [ ] API调用正常

## 七、回滚方案

如迁移出现问题：
1. 恢复环境变量 `MAVEN_REPO` 为原值
2. 从 `D:\MavenRepository` 复制回 `C:\Users\杨鑫\.m2`
3. 确认Maven正常工作后删除D盘备份