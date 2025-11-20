#!/usr/bin/env python3
"""
PDF to Markdown Converter
==========================
Converts all PDF files in the repository to Markdown format.

Features:
- Extracts text from PDF files
- Preserves formatting where possible
- Creates organized directory structure
- Generates index files
- Handles errors gracefully

Dependencies:
- PyPDF2: pip install PyPDF2
- pdfplumber: pip install pdfplumber (recommended for better text extraction)
"""

import os
import sys
import re
from pathlib import Path
from typing import List, Dict, Tuple
import argparse
import logging

# Setup logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    handlers=[
        logging.FileHandler('pdf_conversion.log'),
        logging.StreamHandler()
    ]
)
logger = logging.getLogger(__name__)

# Try to import PDF libraries
try:
    import pdfplumber
    PDF_LIBRARY = 'pdfplumber'
    logger.info("Using pdfplumber for PDF extraction")
except ImportError:
    try:
        import PyPDF2
        PDF_LIBRARY = 'pypdf2'
        logger.info("Using PyPDF2 for PDF extraction")
    except ImportError:
        logger.error("No PDF library found. Please install: pip install pdfplumber PyPDF2")
        sys.exit(1)


class PDFToMarkdownConverter:
    """Convert PDF files to Markdown format."""

    def __init__(self, source_dir: str = "resources", output_dir: str = "markdown_docs"):
        self.source_dir = Path(source_dir)
        self.output_dir = Path(output_dir)
        self.conversion_stats = {
            'total': 0,
            'successful': 0,
            'failed': 0,
            'errors': []
        }

    def sanitize_filename(self, filename: str) -> str:
        """Convert filename to markdown-safe format."""
        # Remove .pdf extension
        name = filename.replace('.pdf', '')
        # Replace spaces with hyphens
        name = name.replace(' ', '-')
        # Remove special characters except hyphens and underscores
        name = re.sub(r'[^\w\-_]', '', name)
        # Convert to lowercase
        name = name.lower()
        return f"{name}.md"

    def extract_text_pdfplumber(self, pdf_path: Path) -> str:
        """Extract text using pdfplumber."""
        text_content = []

        try:
            with pdfplumber.open(pdf_path) as pdf:
                # Extract metadata
                metadata = pdf.metadata
                if metadata:
                    text_content.append("---")
                    text_content.append("# Document Metadata")
                    for key, value in metadata.items():
                        if value:
                            text_content.append(f"**{key}:** {value}")
                    text_content.append("---\n")

                # Extract text from each page
                for i, page in enumerate(pdf.pages, 1):
                    page_text = page.extract_text()
                    if page_text:
                        text_content.append(f"\n## Page {i}\n")
                        text_content.append(page_text)
                        text_content.append("\n---\n")

        except Exception as e:
            logger.error(f"Error extracting text with pdfplumber from {pdf_path}: {e}")
            raise

        return "\n".join(text_content)

    def extract_text_pypdf2(self, pdf_path: Path) -> str:
        """Extract text using PyPDF2."""
        text_content = []

        try:
            with open(pdf_path, 'rb') as file:
                pdf_reader = PyPDF2.PdfReader(file)

                # Extract metadata
                metadata = pdf_reader.metadata
                if metadata:
                    text_content.append("---")
                    text_content.append("# Document Metadata")
                    for key, value in metadata.items():
                        if value:
                            clean_key = key.replace('/', '')
                            text_content.append(f"**{clean_key}:** {value}")
                    text_content.append("---\n")

                # Extract text from each page
                for i, page in enumerate(pdf_reader.pages, 1):
                    page_text = page.extract_text()
                    if page_text:
                        text_content.append(f"\n## Page {i}\n")
                        text_content.append(page_text)
                        text_content.append("\n---\n")

        except Exception as e:
            logger.error(f"Error extracting text with PyPDF2 from {pdf_path}: {e}")
            raise

        return "\n".join(text_content)

    def extract_text(self, pdf_path: Path) -> str:
        """Extract text from PDF using available library."""
        if PDF_LIBRARY == 'pdfplumber':
            return self.extract_text_pdfplumber(pdf_path)
        else:
            return self.extract_text_pypdf2(pdf_path)

    def format_markdown(self, text: str, pdf_filename: str) -> str:
        """Format extracted text as proper Markdown."""
        lines = []

        # Add title
        title = pdf_filename.replace('.pdf', '').replace('-', ' ').replace('_', ' ').title()
        lines.append(f"# {title}\n")
        lines.append(f"> Converted from PDF: `{pdf_filename}`\n")
        lines.append(f"> Conversion Date: {self.get_timestamp()}\n")
        lines.append("---\n")

        # Add content
        lines.append(text)

        # Add footer
        lines.append("\n---")
        lines.append(f"\n*Document converted from PDF format using automated converter*")

        return "\n".join(lines)

    def get_timestamp(self) -> str:
        """Get current timestamp."""
        from datetime import datetime
        return datetime.now().strftime("%Y-%m-%d %H:%M:%S")

    def convert_pdf(self, pdf_path: Path, output_path: Path) -> bool:
        """Convert a single PDF file to Markdown."""
        try:
            logger.info(f"Converting: {pdf_path}")

            # Extract text
            text = self.extract_text(pdf_path)

            if not text.strip():
                logger.warning(f"No text extracted from {pdf_path}")
                return False

            # Format as markdown
            markdown_content = self.format_markdown(text, pdf_path.name)

            # Ensure output directory exists
            output_path.parent.mkdir(parents=True, exist_ok=True)

            # Write to file
            with open(output_path, 'w', encoding='utf-8') as f:
                f.write(markdown_content)

            logger.info(f"Successfully converted to: {output_path}")
            return True

        except Exception as e:
            logger.error(f"Failed to convert {pdf_path}: {e}")
            self.conversion_stats['errors'].append({
                'file': str(pdf_path),
                'error': str(e)
            })
            return False

    def find_all_pdfs(self) -> List[Path]:
        """Find all PDF files in source directory."""
        pdf_files = list(self.source_dir.rglob("*.pdf"))
        logger.info(f"Found {len(pdf_files)} PDF files")
        return pdf_files

    def convert_all(self, max_files: int = None) -> Dict:
        """Convert all PDF files to Markdown."""
        pdf_files = self.find_all_pdfs()

        if max_files:
            pdf_files = pdf_files[:max_files]
            logger.info(f"Limited to {max_files} files for testing")

        self.conversion_stats['total'] = len(pdf_files)

        for pdf_path in pdf_files:
            # Create relative output path
            relative_path = pdf_path.relative_to(self.source_dir)
            md_filename = self.sanitize_filename(pdf_path.name)
            output_path = self.output_dir / relative_path.parent / md_filename

            # Convert
            if self.convert_pdf(pdf_path, output_path):
                self.conversion_stats['successful'] += 1
            else:
                self.conversion_stats['failed'] += 1

        return self.conversion_stats

    def generate_index(self):
        """Generate index files for converted documents."""
        logger.info("Generating index files...")

        # Main index
        index_path = self.output_dir / "INDEX.md"
        with open(index_path, 'w', encoding='utf-8') as f:
            f.write("# DevOps Cloud Resources - Markdown Documentation\n\n")
            f.write(f"> Converted from PDF library on {self.get_timestamp()}\n\n")
            f.write("---\n\n")

            # Group by directory
            for subdir in sorted(self.output_dir.iterdir()):
                if subdir.is_dir():
                    f.write(f"\n## {subdir.name.replace('_', ' ').title()}\n\n")

                    md_files = sorted(subdir.rglob("*.md"))
                    for md_file in md_files:
                        relative_path = md_file.relative_to(self.output_dir)
                        title = md_file.stem.replace('-', ' ').replace('_', ' ').title()
                        f.write(f"- [{title}]({relative_path})\n")

        logger.info(f"Index generated: {index_path}")

    def print_stats(self):
        """Print conversion statistics."""
        print("\n" + "="*60)
        print("CONVERSION STATISTICS")
        print("="*60)
        print(f"Total PDFs:       {self.conversion_stats['total']}")
        print(f"Successful:       {self.conversion_stats['successful']}")
        print(f"Failed:           {self.conversion_stats['failed']}")
        print(f"Success Rate:     {(self.conversion_stats['successful']/self.conversion_stats['total']*100):.1f}%")

        if self.conversion_stats['errors']:
            print("\n" + "-"*60)
            print("ERRORS:")
            print("-"*60)
            for error in self.conversion_stats['errors'][:10]:  # Show first 10
                print(f"\nFile: {error['file']}")
                print(f"Error: {error['error']}")

        print("="*60 + "\n")


def main():
    """Main function."""
    parser = argparse.ArgumentParser(
        description='Convert PDF files to Markdown format',
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  # Convert all PDFs
  python pdf_to_markdown_converter.py

  # Convert first 5 PDFs (testing)
  python pdf_to_markdown_converter.py --test 5

  # Specify custom directories
  python pdf_to_markdown_converter.py --source resources --output docs
        """
    )

    parser.add_argument(
        '--source',
        default='resources',
        help='Source directory containing PDFs (default: resources)'
    )

    parser.add_argument(
        '--output',
        default='markdown_docs',
        help='Output directory for Markdown files (default: markdown_docs)'
    )

    parser.add_argument(
        '--test',
        type=int,
        metavar='N',
        help='Test mode: convert only N files'
    )

    args = parser.parse_args()

    # Create converter
    converter = PDFToMarkdownConverter(args.source, args.output)

    # Convert files
    logger.info("Starting PDF to Markdown conversion...")
    converter.convert_all(max_files=args.test)

    # Generate index
    converter.generate_index()

    # Print statistics
    converter.print_stats()

    logger.info("Conversion complete!")


if __name__ == "__main__":
    main()
