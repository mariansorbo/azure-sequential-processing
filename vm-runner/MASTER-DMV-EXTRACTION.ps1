# ============================================================================
# MASTER DMV EXTRACTION SCRIPT
# ============================================================================
# Projeto: DMV Query Extraction from Power BI Template
# Cliente: Mariano S. (@Mariano99S)
# Versão: 2.3 (FIX: IDs mostrando zero)
# Data: 2025-10-15
# Changelog v2.3:
#   - CORRIGIDO: IDs agora são obtidos diretamente da função Get-NumericID
#   - CORRIGIDO: Removida dependência de lookups que estavam retornando 0
#   - CORRIGIDO: Garantido que todos os IDs sejam gerados corretamente (1, 2, 3...)
# Changelog v2.2:
#   - CORRIGIDO: IDs agora são convertidos explicitamente para [int] antes da exportação
#   - CORRIGIDO: Garantido que todos os IDs sejam números válidos (não vazios)
# Changelog v2.1:
#   - Convertidos todos os IDs de GUID para números sequenciais (1, 2, 3...)
#   - Mantida integridade referencial entre tabelas relacionadas
# Changelog v2.0:
#   - Adicionada coluna "Reporte" (nome do relatório) em todas as queries
#   - Ajustadas colunas para corresponder exatamente às especificações DMV
#   - TMSCHEMA_TABLES: ID, Name, IsHidden, TableStorageID, ModifiedTime, StructureModifiedTime
#   - TMSCHEMA_COLUMNS: ID, TableID, ExplicitName, IsHidden, ColumnStorageID, Type, SourceColumn, Expression, ModifiedTime, StructureModifiedTime, DisplayFolder
#   - TMSCHEMA_MEASURES: ID, TableID, Name, DataType, Expression, IsHidden, ModifiedTime, StructureModifiedTime, DisplayFolder
#   - TMSCHEMA_RELATIONSHIPS: ID, FromTableID, FromColumnID, FromCardinality, ToTableID, ToColumnID, ToCardinality, ModifiedTime
#   - TMSCHEMA_PARTITIONS: ID, TableID, Name, Description, DataSourceID, QueryDefinition
# ============================================================================

param(
    [Parameter(Mandatory=$false)]
    [string]$PbitPath = "C:\Users\adminUser\Downloads\reporte Test.pbit",

    [Parameter(Mandatory=$false)]
    [string]$OutputExcel = ".\DMV-Results.xlsx",

    [Parameter(Mandatory=$false)]
    [string]$LogFile = ".\DMV-Extraction.log",

    [Parameter(Mandatory=$false)]
    [bool]$ShutdownVM = $false
)

# ============================================================================
# CONFIGURAÇÕES
# ============================================================================

$ErrorActionPreference = "Stop"
$startTime = Get-Date

# ============================================================================
# FUNÇÕES DE LOGGING
# ============================================================================

function Write-Log {
    param(
        [string]$Message,
        [ValidateSet("INFO", "SUCCESS", "WARNING", "ERROR")]
        [string]$Level = "INFO"
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logMessage = "[$timestamp] [$Level] $Message"

    # Escrever no arquivo de log (com retry)
    $retries = 3
    for ($i = 0; $i -lt $retries; $i++) {
        try {
            $logMessage | Out-File -FilePath $LogFile -Append -Encoding UTF8 -ErrorAction Stop
            break
        } catch {
            if ($i -eq ($retries - 1)) {
                # Última tentativa falhou, apenas escrever no console
            } else {
                Start-Sleep -Milliseconds 100
            }
        }
    }

    # Escrever no console com cores
    switch ($Level) {
        "INFO"    { Write-Host $Message -ForegroundColor Cyan }
        "SUCCESS" { Write-Host $Message -ForegroundColor Green }
        "WARNING" { Write-Host $Message -ForegroundColor Yellow }
        "ERROR"   { Write-Host $Message -ForegroundColor Red }
    }
}

function Write-Step {
    param([string]$Message)
    Write-Host ""
    Write-Host "===============================================================" -ForegroundColor Gray
    Write-Log -Message $Message -Level "INFO"
    Write-Host "===============================================================" -ForegroundColor Gray
}

# ============================================================================
# FUNÇÕES AUXILIARES
# ============================================================================

# Hashtables globais para mapeamento GUID → Número
$script:guidToNumericID = @{}
$script:tableIDCounter = 0
$script:columnIDCounter = 0
$script:measureIDCounter = 0
$script:relationshipIDCounter = 0
$script:partitionIDCounter = 0

function Get-NumericID {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Type,  # "table", "column", "measure", "relationship", "partition"
        [Parameter(Mandatory=$false)]
        [string]$LineageTag,
        [Parameter(Mandatory=$false)]
        [string]$Name
    )

    # Criar chave única para o objeto
    $key = if ($LineageTag) {
        "$Type`:$LineageTag"
    } elseif ($Name) {
        "$Type`:$Name"
    } else {
        "$Type`:$(New-Guid)"
    }

    # Se já existe mapeamento, retornar o ID numérico existente
    if ($script:guidToNumericID.ContainsKey($key)) {
        $existingID = $script:guidToNumericID[$key]
        return [int]$existingID
    }

    # Gerar novo ID numérico sequencial
    $numericID = switch ($Type) {
        "table"        { ++$script:tableIDCounter }
        "column"       { ++$script:columnIDCounter }
        "measure"      { ++$script:measureIDCounter }
        "relationship" { ++$script:relationshipIDCounter }
        "partition"    { ++$script:partitionIDCounter }
        default        { 0 }
    }

    # Armazenar mapeamento
    $script:guidToNumericID[$key] = $numericID

    # Retornar como inteiro explicitamente
    return [int]$numericID
}

function Get-SafeValue {
    param(
        [Parameter(Mandatory=$false)]
        $Value,
        [Parameter(Mandatory=$false)]
        $Default = ""
    )

    if ($null -eq $Value) {
        return $Default
    }
    return $Value
}

# ============================================================================
# INÍCIO DO SCRIPT
# ============================================================================

Write-Host ""
Write-Host "+===============================================================+" -ForegroundColor Cyan
Write-Host "|                                                               |" -ForegroundColor Cyan
Write-Host "|           DMV EXTRACTION TOOL - VERSÃO 2.1                    |" -ForegroundColor Green
Write-Host "|           (IDs numéricos sequenciais)                         |" -ForegroundColor Green
Write-Host "|                                                               |" -ForegroundColor Cyan
Write-Host "+===============================================================+" -ForegroundColor Cyan
Write-Host ""

# Extrair nome do relatório do arquivo .pbit
$reportName = [System.IO.Path]::GetFileNameWithoutExtension($PbitPath)

# Inicializar log
if (Test-Path $LogFile) { Remove-Item $LogFile -Force }
Write-Log -Message "=== INICIANDO EXTRAÇÃO DMV ===" -Level "INFO"
Write-Log -Message "Nome do Relatório: $reportName" -Level "INFO"
Write-Log -Message "Arquivo .pbit: $PbitPath" -Level "INFO"
Write-Log -Message "Arquivo Excel: $OutputExcel" -Level "INFO"
Write-Log -Message "Shutdown VM: $ShutdownVM" -Level "INFO"

# ============================================================================
# ETAPA 1: VALIDAÇÕES
# ============================================================================

Write-Step "[1/7] VALIDANDO AMBIENTE"

try {
    # Verificar se arquivo .pbit existe
    if (-not (Test-Path $PbitPath)) {
        throw "Arquivo .pbit não encontrado: $PbitPath"
    }
    $pbitFile = Get-Item $PbitPath
    Write-Log -Message "[OK] Arquivo .pbit encontrado: $($pbitFile.Name) ($([math]::Round($pbitFile.Length/1KB, 2)) KB)" -Level "SUCCESS"

    # Verificar PowerShell version
    $psVersion = $PSVersionTable.PSVersion
    Write-Log -Message "[OK] PowerShell versão: $psVersion" -Level "SUCCESS"

    # Verificar espaço em disco
    $outputDir = Split-Path -Path $OutputExcel -Parent
    if (-not $outputDir) { $outputDir = "." }
    $drive = (Get-Item $outputDir).PSDrive
    $freeSpace = (Get-PSDrive $drive.Name).Free / 1GB
    if ($freeSpace -lt 1) {
        Write-Log -Message "[AVISO] Pouco espaço em disco: $([math]::Round($freeSpace, 2)) GB" -Level "WARNING"
    } else {
        Write-Log -Message "[OK] Espaço em disco: $([math]::Round($freeSpace, 2)) GB" -Level "SUCCESS"
    }

} catch {
    Write-Log -Message "ERRO na validação: $_" -Level "ERROR"
    exit 1
}

# ============================================================================
# ETAPA 2: EXTRAIR MODEL.BIM
# ============================================================================

Write-Step "[2/7] EXTRAINDO MODEL.BIM DO .PBIT"

try {
    $extractDir = ".\temp_extract_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
    New-Item -ItemType Directory -Path $extractDir -Force | Out-Null
    Write-Log -Message "Diretório temporário criado: $extractDir" -Level "INFO"

    # Copiar .pbit como .zip
    $zipPath = "$extractDir\temp.zip"
    Copy-Item $PbitPath $zipPath -Force
    Write-Log -Message "Arquivo copiado como ZIP" -Level "INFO"

    # Extrair conteúdo
    Expand-Archive -Path $zipPath -DestinationPath "$extractDir\contents" -Force
    Write-Log -Message "Conteúdo extraído" -Level "INFO"

    # Localizar DataModelSchema
    $modelBimSource = Get-ChildItem -Path "$extractDir\contents" -Filter "DataModelSchema" -Recurse | Select-Object -First 1
    if (-not $modelBimSource) {
        throw "DataModelSchema não encontrado no arquivo .pbit"
    }
    Write-Log -Message "DataModelSchema localizado: $($modelBimSource.FullName)" -Level "INFO"

    # Ler com encoding correto (Unicode UTF-16)
    $bytes = [System.IO.File]::ReadAllBytes($modelBimSource.FullName)
    $modelJson = [System.Text.Encoding]::Unicode.GetString($bytes)
    Write-Log -Message "[OK] Model.bim lido com sucesso ($($modelJson.Length) caracteres)" -Level "SUCCESS"

    # Parsear JSON
    $model = $modelJson | ConvertFrom-Json
    Write-Log -Message "[OK] JSON parseado com sucesso" -Level "SUCCESS"
    Write-Log -Message "[OK] Modelo contém $($model.model.tables.Count) tabelas" -Level "SUCCESS"

} catch {
    Write-Log -Message "ERRO ao extrair Model.bim: $_" -Level "ERROR"
    if (Test-Path $extractDir) { Remove-Item $extractDir -Recurse -Force -ErrorAction SilentlyContinue }
    exit 1
}

# ============================================================================
# ETAPA 3: VALIDAR ESTRUTURA DO MODELO
# ============================================================================

Write-Step "[3/7] VALIDANDO ESTRUTURA DO MODELO"

try {
    $stats = @{
        Tables = 0
        Columns = 0
        Measures = 0
        Relationships = 0
        Partitions = 0
    }

    # Contar tabelas
    $stats.Tables = $model.model.tables.Count

    # Contar colunas
    foreach ($table in $model.model.tables) {
        if ($table.columns) {
            $stats.Columns += $table.columns.Count
        }
    }

    # Contar medidas
    foreach ($table in $model.model.tables) {
        if ($table.measures) {
            $stats.Measures += $table.measures.Count
        }
    }

    # Contar relacionamentos
    if ($model.model.relationships) {
        $stats.Relationships = $model.model.relationships.Count
    }

    # Contar partições
    foreach ($table in $model.model.tables) {
        if ($table.partitions) {
            $stats.Partitions += $table.partitions.Count
        }
    }

    Write-Log -Message "[OK] Tabelas: $($stats.Tables)" -Level "SUCCESS"
    Write-Log -Message "[OK] Colunas: $($stats.Columns)" -Level "SUCCESS"
    Write-Log -Message "[OK] Medidas: $($stats.Measures)" -Level "SUCCESS"
    Write-Log -Message "[OK] Relacionamentos: $($stats.Relationships)" -Level "SUCCESS"
    Write-Log -Message "[OK] Partições: $($stats.Partitions)" -Level "SUCCESS"

    if ($stats.Tables -eq 0) {
        throw "Modelo não contém tabelas"
    }

} catch {
    Write-Log -Message "ERRO ao validar modelo: $_" -Level "ERROR"
    if (Test-Path $extractDir) { Remove-Item $extractDir -Recurse -Force -ErrorAction SilentlyContinue }
    exit 1
}

# ============================================================================
# ETAPA 4: EXTRAIR METADADOS (QUERIES DMV)
# ============================================================================

Write-Step "[4/7] EXTRAINDO METADADOS (SIMULANDO QUERIES DMV)"

try {
    $results = @{}

    # Criar lookups de IDs numéricos para tabelas e colunas (necessário para relationships)
    Write-Log -Message "Criando lookups de IDs numéricos..." -Level "INFO"
    $tableLookup = @{}
    $columnLookup = @{}

    foreach ($table in $model.model.tables) {
        $tableID = Get-NumericID -Type "table" -LineageTag $table.lineageTag -Name $table.name
        $tableLookup[$table.name] = $tableID

        if ($table.columns) {
            foreach ($column in $table.columns) {
                $columnID = Get-NumericID -Type "column" -LineageTag $column.lineageTag -Name $column.name
                $columnKey = "$($table.name).$($column.name)"
                $columnLookup[$columnKey] = $columnID
            }
        }
    }
    Write-Log -Message "[OK] Lookups criados: $($tableLookup.Count) tabelas, $($columnLookup.Count) colunas" -Level "SUCCESS"

    # TMSCHEMA_TABLES
    # Colunas: Reporte, ID, Name, IsHidden, TableStorageID, ModifiedTime, StructureModifiedTime
    Write-Log -Message "Extraindo TMSCHEMA_TABLES..." -Level "INFO"
    $tables = @()
    foreach ($table in $model.model.tables) {
        # Obter ID diretamente da função para garantir que seja gerado
        $tableID = Get-NumericID -Type "table" -LineageTag $table.lineageTag -Name $table.name
        $tables += [PSCustomObject]@{
            Reporte = $reportName
            ID = [int]$tableID
            Name = Get-SafeValue $table.name ""
            IsHidden = Get-SafeValue $table.isHidden $false
            TableStorageID = [int]$tableID
            ModifiedTime = Get-SafeValue $table.modifiedTime (Get-Date -Format "yyyy-MM-ddTHH:mm:ss")
            StructureModifiedTime = Get-SafeValue $table.structureModifiedTime (Get-Date -Format "yyyy-MM-ddTHH:mm:ss")
        }
    }
    $results["TMSCHEMA_TABLES"] = $tables
    Write-Log -Message "[OK] TMSCHEMA_TABLES: $($tables.Count) registros" -Level "SUCCESS"

    # TMSCHEMA_COLUMNS
    # Colunas: Reporte, ID, TableID, ExplicitName, IsHidden, ColumnStorageID, Type, SourceColumn, Expression, ModifiedTime, StructureModifiedTime, DisplayFolder
    Write-Log -Message "Extraindo TMSCHEMA_COLUMNS..." -Level "INFO"
    $columns = @()
    foreach ($table in $model.model.tables) {
        # Obter ID da tabela diretamente
        $tableID = Get-NumericID -Type "table" -LineageTag $table.lineageTag -Name $table.name
        if ($table.columns) {
            foreach ($column in $table.columns) {
                # Obter ID da coluna diretamente
                $columnID = Get-NumericID -Type "column" -LineageTag $column.lineageTag -Name $column.name

                $columns += [PSCustomObject]@{
                    Reporte = $reportName
                    ID = [int]$columnID
                    TableID = [int]$tableID
                    ExplicitName = Get-SafeValue $column.name ""
                    IsHidden = Get-SafeValue $column.isHidden $false
                    ColumnStorageID = [int]$columnID
                    Type = Get-SafeValue $column.type "column"
                    SourceColumn = Get-SafeValue $column.sourceColumn ""
                    Expression = if ($column.expression) { $column.expression -join "`n" } else { "" }
                    ModifiedTime = Get-SafeValue $column.modifiedTime (Get-Date -Format "yyyy-MM-ddTHH:mm:ss")
                    StructureModifiedTime = Get-SafeValue $column.structureModifiedTime (Get-Date -Format "yyyy-MM-ddTHH:mm:ss")
                    DisplayFolder = Get-SafeValue $column.displayFolder ""
                }
            }
        }
    }
    $results["TMSCHEMA_COLUMNS"] = $columns
    Write-Log -Message "[OK] TMSCHEMA_COLUMNS: $($columns.Count) registros" -Level "SUCCESS"

    # TMSCHEMA_MEASURES
    # Colunas: Reporte, ID, TableID, Name, DataType, Expression, IsHidden, ModifiedTime, StructureModifiedTime, DisplayFolder
    Write-Log -Message "Extraindo TMSCHEMA_MEASURES..." -Level "INFO"
    $measures = @()
    foreach ($table in $model.model.tables) {
        # Obter ID da tabela diretamente
        $tableID = Get-NumericID -Type "table" -LineageTag $table.lineageTag -Name $table.name
        if ($table.measures) {
            foreach ($measure in $table.measures) {
                $measureID = Get-NumericID -Type "measure" -LineageTag $measure.lineageTag -Name $measure.name

                $measures += [PSCustomObject]@{
                    Reporte = $reportName
                    ID = [int]$measureID
                    TableID = [int]$tableID
                    Name = Get-SafeValue $measure.name ""
                    DataType = Get-SafeValue $measure.dataType "variant"
                    Expression = if ($measure.expression) { $measure.expression -join "`n" } else { "" }
                    IsHidden = Get-SafeValue $measure.isHidden $false
                    ModifiedTime = Get-SafeValue $measure.modifiedTime (Get-Date -Format "yyyy-MM-ddTHH:mm:ss")
                    StructureModifiedTime = Get-SafeValue $measure.structureModifiedTime (Get-Date -Format "yyyy-MM-ddTHH:mm:ss")
                    DisplayFolder = Get-SafeValue $measure.displayFolder ""
                }
            }
        }
    }
    $results["TMSCHEMA_MEASURES"] = $measures
    Write-Log -Message "[OK] TMSCHEMA_MEASURES: $($measures.Count) registros" -Level "SUCCESS"

    # TMSCHEMA_RELATIONSHIPS
    # Colunas: Reporte, ID, FromTableID, FromColumnID, FromCardinality, ToTableID, ToColumnID, ToCardinality, ModifiedTime
    Write-Log -Message "Extraindo TMSCHEMA_RELATIONSHIPS..." -Level "INFO"
    $relationships = @()
    if ($model.model.relationships) {
        foreach ($rel in $model.model.relationships) {
            $relID = Get-NumericID -Type "relationship" -LineageTag $rel.name -Name $rel.name

            # Buscar tabelas e colunas referenciadas para obter seus IDs
            $fromTableID = 0
            $toTableID = 0
            $fromColumnID = 0
            $toColumnID = 0

            # Encontrar FromTable e FromColumn
            foreach ($table in $model.model.tables) {
                if ($table.name -eq $rel.fromTable) {
                    $fromTableID = Get-NumericID -Type "table" -LineageTag $table.lineageTag -Name $table.name
                    if ($table.columns) {
                        foreach ($column in $table.columns) {
                            if ($column.name -eq $rel.fromColumn) {
                                $fromColumnID = Get-NumericID -Type "column" -LineageTag $column.lineageTag -Name $column.name
                                break
                            }
                        }
                    }
                    break
                }
            }

            # Encontrar ToTable e ToColumn
            foreach ($table in $model.model.tables) {
                if ($table.name -eq $rel.toTable) {
                    $toTableID = Get-NumericID -Type "table" -LineageTag $table.lineageTag -Name $table.name
                    if ($table.columns) {
                        foreach ($column in $table.columns) {
                            if ($column.name -eq $rel.toColumn) {
                                $toColumnID = Get-NumericID -Type "column" -LineageTag $column.lineageTag -Name $column.name
                                break
                            }
                        }
                    }
                    break
                }
            }

            $relationships += [PSCustomObject]@{
                Reporte = $reportName
                ID = [int]$relID
                FromTableID = [int]$fromTableID
                FromColumnID = [int]$fromColumnID
                FromCardinality = Get-SafeValue $rel.fromCardinality "many"
                ToTableID = [int]$toTableID
                ToColumnID = [int]$toColumnID
                ToCardinality = Get-SafeValue $rel.toCardinality "one"
                ModifiedTime = Get-SafeValue $rel.modifiedTime (Get-Date -Format "yyyy-MM-ddTHH:mm:ss")
            }
        }
    }
    $results["TMSCHEMA_RELATIONSHIPS"] = $relationships
    Write-Log -Message "[OK] TMSCHEMA_RELATIONSHIPS: $($relationships.Count) registros" -Level "SUCCESS"

    # TMSCHEMA_PARTITIONS
    # Colunas: Reporte, ID, TableID, Name, Description, DataSourceID, QueryDefinition
    Write-Log -Message "Extraindo TMSCHEMA_PARTITIONS..." -Level "INFO"
    $partitions = @()
    foreach ($table in $model.model.tables) {
        # Obter ID da tabela diretamente
        $tableID = Get-NumericID -Type "table" -LineageTag $table.lineageTag -Name $table.name
        if ($table.partitions) {
            foreach ($partition in $table.partitions) {
                $partitionID = Get-NumericID -Type "partition" -LineageTag $partition.name -Name $partition.name

                # Extrair DataSourceID e QueryDefinition da source
                $dataSourceID = ""
                $queryDefinition = ""
                if ($partition.source) {
                    $dataSourceID = Get-SafeValue $partition.source.dataSource ""
                    if ($partition.source.expression) {
                        $queryDefinition = $partition.source.expression -join "`n"
                    } elseif ($partition.source.query) {
                        $queryDefinition = $partition.source.query
                    }
                }

                $partitions += [PSCustomObject]@{
                    Reporte = $reportName
                    ID = [int]$partitionID
                    TableID = [int]$tableID
                    Name = Get-SafeValue $partition.name ""
                    Description = Get-SafeValue $partition.description ""
                    DataSourceID = $dataSourceID
                    QueryDefinition = $queryDefinition
                }
            }
        }
    }
    $results["TMSCHEMA_PARTITIONS"] = $partitions
    Write-Log -Message "[OK] TMSCHEMA_PARTITIONS: $($partitions.Count) registros" -Level "SUCCESS"

} catch {
    Write-Log -Message "ERRO ao extrair metadados: $_" -Level "ERROR"
    if (Test-Path $extractDir) { Remove-Item $extractDir -Recurse -Force -ErrorAction SilentlyContinue }
    exit 1
}

# ============================================================================
# ETAPA 5: EXPORTAR PARA EXCEL
# ============================================================================

Write-Step "[5/7] EXPORTANDO PARA EXCEL"

try {
    # Verificar se módulo ImportExcel está disponível
    if (-not (Get-Module -ListAvailable -Name ImportExcel)) {
        Write-Log -Message "Módulo ImportExcel não encontrado. Instalando..." -Level "WARNING"

        # Instalar NuGet provider se necessário
        if (-not (Get-PackageProvider -Name NuGet -ErrorAction SilentlyContinue)) {
            Write-Log -Message "Instalando NuGet provider..." -Level "INFO"
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Scope CurrentUser | Out-Null
        }

        # Instalar ImportExcel
        Install-Module -Name ImportExcel -Force -Scope CurrentUser -ErrorAction Stop
        Write-Log -Message "[OK] Módulo ImportExcel instalado" -Level "SUCCESS"
    }

    Import-Module ImportExcel -ErrorAction Stop
    Write-Log -Message "[OK] Módulo ImportExcel carregado" -Level "SUCCESS"

    # Remover arquivo Excel existente se houver
    if (Test-Path $OutputExcel) {
        Remove-Item $OutputExcel -Force
        Write-Log -Message "Arquivo Excel existente removido" -Level "INFO"
    }

    # Exportar cada query para um sheet
    $sheetOrder = @("TMSCHEMA_TABLES", "TMSCHEMA_COLUMNS", "TMSCHEMA_MEASURES", "TMSCHEMA_RELATIONSHIPS", "TMSCHEMA_PARTITIONS")

    foreach ($sheetName in $sheetOrder) {
        if ($results.ContainsKey($sheetName)) {
            $data = $results[$sheetName]

            if ($data.Count -gt 0) {
                $data | Export-Excel -Path $OutputExcel `
                    -WorksheetName $sheetName `
                    -AutoSize `
                    -TableName $sheetName `
                    -TableStyle Medium2 `
                    -FreezeTopRow `
                    -BoldTopRow

                Write-Log -Message "[OK] Sheet '$sheetName' criado com $($data.Count) registros" -Level "SUCCESS"
            } else {
                Write-Log -Message "[AVISO] Sheet '$sheetName' vazio (0 registros)" -Level "WARNING"
            }
        }
    }

    # Verificar se arquivo foi criado
    if (Test-Path $OutputExcel) {
        $excelFile = Get-Item $OutputExcel
        Write-Log -Message "[OK] Arquivo Excel criado com sucesso!" -Level "SUCCESS"
        Write-Log -Message "  Localização: $($excelFile.FullName)" -Level "INFO"
        Write-Log -Message "  Tamanho: $([math]::Round($excelFile.Length/1KB, 2)) KB" -Level "INFO"
    } else {
        throw "Arquivo Excel não foi criado"
    }

} catch {
    Write-Log -Message "ERRO ao exportar para Excel: $_" -Level "ERROR"
    Write-Log -Message "Tentando exportar para CSV como fallback..." -Level "WARNING"

    try {
        $csvDir = ".\DMV-Results-CSV"
        if (Test-Path $csvDir) { Remove-Item $csvDir -Recurse -Force }
        New-Item -ItemType Directory -Path $csvDir -Force | Out-Null

        foreach ($queryName in $results.Keys) {
            $csvPath = "$csvDir\$queryName.csv"
            $results[$queryName] | Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8
            Write-Log -Message "[OK] CSV criado: $csvPath ($($results[$queryName].Count) registros)" -Level "SUCCESS"
        }

        Write-Log -Message "[OK] Arquivos CSV criados em: $csvDir" -Level "SUCCESS"
    } catch {
        Write-Log -Message "ERRO ao exportar para CSV: $_" -Level "ERROR"
        if (Test-Path $extractDir) { Remove-Item $extractDir -Recurse -Force -ErrorAction SilentlyContinue }
        exit 1
    }
}

# ============================================================================
# ETAPA 6: LIMPEZA
# ============================================================================

Write-Step "[6/7] LIMPANDO ARQUIVOS TEMPORÁRIOS"

try {
    if (Test-Path $extractDir) {
        Remove-Item $extractDir -Recurse -Force
        Write-Log -Message "[OK] Diretório temporário removido: $extractDir" -Level "SUCCESS"
    }
} catch {
    Write-Log -Message "[AVISO] Não foi possível remover diretório temporário: $_" -Level "WARNING"
}

# ============================================================================
# ETAPA 7: RELATÓRIO FINAL
# ============================================================================

Write-Step "[7/7] GERANDO RELATÓRIO FINAL"

$endTime = Get-Date
$duration = $endTime - $startTime

Write-Host ""
Write-Host "+===============================================================+" -ForegroundColor Green
Write-Host "|                                                               |" -ForegroundColor Green
Write-Host "|              [OK] EXTRAÇÃO CONCLUÍDA COM SUCESSO!                |" -ForegroundColor Green
Write-Host "|                                                               |" -ForegroundColor Green
Write-Host "+===============================================================+" -ForegroundColor Green
Write-Host ""

Write-Log -Message "=== RESUMO DA EXTRAÇÃO ===" -Level "SUCCESS"
Write-Log -Message "Arquivo .pbit: $PbitPath" -Level "INFO"
Write-Log -Message "Arquivo Excel: $OutputExcel" -Level "INFO"
Write-Log -Message "Tempo de execução: $($duration.TotalSeconds) segundos" -Level "INFO"
Write-Host ""
Write-Log -Message "Dados extraídos:" -Level "INFO"
foreach ($queryName in $results.Keys | Sort-Object) {
    Write-Log -Message "  - $queryName : $($results[$queryName].Count) registros" -Level "INFO"
}
Write-Host ""
Write-Log -Message "Log completo salvo em: $LogFile" -Level "INFO"

# ============================================================================
# SHUTDOWN VM (SE SOLICITADO)
# ============================================================================

if ($ShutdownVM) {
    Write-Host ""
    Write-Host "+===============================================================+" -ForegroundColor Yellow
    Write-Host "|                                                               |" -ForegroundColor Yellow
    Write-Host "|              [AVISO] DESLIGANDO VM EM 60 SEGUNDOS [AVISO]                 |" -ForegroundColor Yellow
    Write-Host "|                                                               |" -ForegroundColor Yellow
    Write-Host "+===============================================================+" -ForegroundColor Yellow
    Write-Host ""

    Write-Log -Message "VM será desligada em 60 segundos..." -Level "WARNING"
    Write-Log -Message "Pressione Ctrl+C para cancelar" -Level "WARNING"

    for ($i = 60; $i -gt 0; $i--) {
        Write-Host "`rDesligando em $i segundos... " -NoNewline -ForegroundColor Yellow
        Start-Sleep -Seconds 1
    }

    Write-Host ""
    Write-Log -Message "Desligando VM agora..." -Level "WARNING"
    Stop-Computer -Force
} else {
    Write-Host ""
    Write-Log -Message "VM não será desligada (use -ShutdownVM `$true para desligar automaticamente)" -Level "INFO"
}

Write-Host ""
Write-Host "===============================================================" -ForegroundColor Cyan
Write-Host "Script finalizado com sucesso!" -ForegroundColor Green
Write-Host "===============================================================" -ForegroundColor Cyan
Write-Host ""

exit 0