"""
Excel Merge Script for Azure Sequential Processing
===================================================
Consolidates multiple Excel files (DMV extraction results) into a single master file.

Each input Excel file has 5 sheets:
- TMSCHEMA_TABLES
- TMSCHEMA_COLUMNS
- TMSCHEMA_MEASURES
- TMSCHEMA_RELATIONSHIPS
- TMSCHEMA_PARTITIONS

This script:
1. Reads all input Excel files
2. Consolidates sheets with the same name
3. Adds a "Source" column indicating the origin file
4. Generates a master_structure.xlsx with 5 consolidated sheets

Author: Caua Alves
Client: Mariano S. (@Mariano99S)
Project: Sequential Processing Project
Date: 2025-10-21
"""

import sys
import argparse
import logging
from pathlib import Path
from typing import List
import pandas as pd
from openpyxl import Workbook
from openpyxl.utils.dataframe import dataframe_to_rows

# ============================================================================
# CONFIGURATION
# ============================================================================

# Expected sheet names (as per DMV extraction output)
EXPECTED_SHEETS = [
    "TMSCHEMA_TABLES",
    "TMSCHEMA_COLUMNS",
    "TMSCHEMA_MEASURES",
    "TMSCHEMA_RELATIONSHIPS",
    "TMSCHEMA_PARTITIONS"
]

# Logging configuration
LOG_FORMAT = "%(asctime)s - %(name)s - %(levelname)s - %(message)s"
logging.basicConfig(level=logging.INFO, format=LOG_FORMAT)
logger = logging.getLogger("MergeExcel")

# ============================================================================
# MERGE FUNCTIONS
# ============================================================================

def merge_excel_files(input_files: List[Path], output_file: Path) -> bool:
    """
    Merge multiple Excel files into a single consolidated file.
    
    Args:
        input_files: List of paths to input Excel files
        output_file: Path to output merged Excel file
    
    Returns:
        True if successful, False otherwise
    """
    logger.info(f"Starting merge of {len(input_files)} Excel files")
    logger.info(f"Output file: {output_file}")
    
    try:
        # Dictionary to store consolidated DataFrames for each sheet
        consolidated_sheets = {sheet_name: [] for sheet_name in EXPECTED_SHEETS}
        
        # Process each input file
        for input_file in input_files:
            logger.info(f"Processing: {input_file.name}")
            
            # Get source file name (without extension)
            source_name = input_file.stem
            
            # Read all sheets from the Excel file
            try:
                excel_data = pd.read_excel(input_file, sheet_name=None, engine='openpyxl')
            except Exception as e:
                logger.error(f"Failed to read {input_file.name}: {e}")
                continue
            
            # Process each expected sheet
            for sheet_name in EXPECTED_SHEETS:
                if sheet_name in excel_data:
                    df = excel_data[sheet_name]
                    
                    # Add "Source" column at the beginning
                    df.insert(0, 'Source', source_name)
                    
                    # Add to consolidated list
                    consolidated_sheets[sheet_name].append(df)
                    
                    logger.debug(f"  - {sheet_name}: {len(df)} rows")
                else:
                    logger.warning(f"  - {sheet_name}: NOT FOUND in {input_file.name}")
        
        # Create output Excel file with consolidated sheets
        logger.info("Creating consolidated Excel file...")
        
        with pd.ExcelWriter(output_file, engine='openpyxl') as writer:
            for sheet_name in EXPECTED_SHEETS:
                if consolidated_sheets[sheet_name]:
                    # Concatenate all DataFrames for this sheet
                    merged_df = pd.concat(
                        consolidated_sheets[sheet_name], 
                        ignore_index=True
                    )
                    
                    # Write to Excel
                    merged_df.to_excel(writer, sheet_name=sheet_name, index=False)
                    
                    logger.info(f"  - {sheet_name}: {len(merged_df)} total rows from {len(consolidated_sheets[sheet_name])} files")
                else:
                    logger.warning(f"  - {sheet_name}: No data to consolidate")
        
        logger.info(f"Successfully created merged file: {output_file}")
        logger.info(f"File size: {output_file.stat().st_size / 1024:.2f} KB")
        
        return True
    
    except Exception as e:
        logger.error(f"Error during merge operation: {e}")
        return False

# ============================================================================
# VALIDATION FUNCTIONS
# ============================================================================

def validate_input_files(input_files: List[Path]) -> bool:
    """
    Validate that all input files exist and are readable.
    
    Args:
        input_files: List of paths to input Excel files
    
    Returns:
        True if all files are valid, False otherwise
    """
    if not input_files:
        logger.error("No input files provided")
        return False
    
    all_valid = True
    
    for file_path in input_files:
        if not file_path.exists():
            logger.error(f"File not found: {file_path}")
            all_valid = False
        elif not file_path.is_file():
            logger.error(f"Not a file: {file_path}")
            all_valid = False
        elif file_path.suffix.lower() not in ['.xlsx', '.xls']:
            logger.error(f"Not an Excel file: {file_path}")
            all_valid = False
    
    return all_valid

# ============================================================================
# COMMAND LINE INTERFACE
# ============================================================================

def main():
    """Main entry point for command-line usage."""
    parser = argparse.ArgumentParser(
        description="Merge multiple DMV extraction Excel files into a single master file"
    )
    
    parser.add_argument(
        'input_files',
        nargs='+',
        type=Path,
        help='Input Excel files to merge'
    )
    
    parser.add_argument(
        '-o', '--output',
        type=Path,
        default=Path('master_structure.xlsx'),
        help='Output merged Excel file (default: master_structure.xlsx)'
    )
    
    parser.add_argument(
        '-v', '--verbose',
        action='store_true',
        help='Enable verbose logging'
    )
    
    args = parser.parse_args()
    
    # Set logging level
    if args.verbose:
        logging.getLogger().setLevel(logging.DEBUG)
    
    # Validate input files
    if not validate_input_files(args.input_files):
        logger.error("Input file validation failed")
        sys.exit(1)
    
    # Perform merge
    success = merge_excel_files(args.input_files, args.output)
    
    if success:
        logger.info("Merge completed successfully!")
        sys.exit(0)
    else:
        logger.error("Merge failed!")
        sys.exit(1)

# ============================================================================
# PROGRAMMATIC API
# ============================================================================

def merge_files(input_files: List[str], output_file: str) -> bool:
    """
    Programmatic API for merging Excel files.
    
    Args:
        input_files: List of input file paths (as strings)
        output_file: Output file path (as string)
    
    Returns:
        True if successful, False otherwise
    
    Example:
        >>> from merge_excel import merge_files
        >>> success = merge_files(
        ...     ['file1.xlsx', 'file2.xlsx', 'file3.xlsx'],
        ...     'master.xlsx'
        ... )
    """
    input_paths = [Path(f) for f in input_files]
    output_path = Path(output_file)
    
    if not validate_input_files(input_paths):
        return False
    
    return merge_excel_files(input_paths, output_path)

if __name__ == "__main__":
    main()

