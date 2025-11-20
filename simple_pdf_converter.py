#!/usr/bin/env python3
"""
Simple PDF to Markdown Converter
=================================
Converts PDF files to Markdown using PyPDF2.
Simpler version without complex dependencies.
"""

import os
import sys
from pathlib import Path
from datetime import datetime
import re

try:
    from PyPDF2 import PdfReader
except ImportError:
    print("ERROR: PyPDF2 not found. Install with: pip install PyPDF2")
    sys.exit(1)


class SimplePDFConverter:
    """Simple PDF to Markdown converter."""

    def __init__(self, source_dir="resources", output_dir="markdown_docs"):
        self.source_dir = Path(source_dir)
        self.output_dir = Path(output_dir)
        self.stats = {'total': 0, 'success': 0, 'failed': 0, 'errors': []}

    def sanitize_filename(self, filename):
        """Convert filename to markdown-safe format."""
        name = filename.replace('.pdf', '').replace(' ', '-')
        name = re.sub(r'[^\w\-]', '', name)
        return f"{name.lower()}.md"

    def extract_text(self, pdf_path):
        """Extract text from PDF file."""
        try:
            with open(pdf_path, 'rb') as file:
                reader = PdfReader(file)

                content = []

                # Add metadata
                if reader.metadata:
                    content.append("---")
                    content.append("# Document Metadata\n")
                    for key, value in reader.metadata.items():
                        if value:
                            clean_key = key.replace('/', '')
                            content.append(f"**{clean_key}:** {value}  ")
                    content.append("\n---\n")

                # Extract pages
                for i, page in enumerate(reader.pages, 1):
                    text = page.extract_text()
                    if text:
                        content.append(f"\n## Page {i}\n")
                        content.append(text)
                        content.append("\n---\n")

                return "\n".join(content)
        except Exception as e:
            print(f"ERROR extracting {pdf_path}: {e}")
            return None

    def create_markdown(self, text, pdf_name):
        """Format as markdown document."""
        title = pdf_name.replace('.pdf', '').replace('-', ' ').replace('_', ' ').title()
        timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")

        md = []
        md.append(f"# {title}\n")
        md.append(f"> **Source:** `{pdf_name}`  ")
        md.append(f"> **Converted:** {timestamp}\n")
        md.append("---\n")
        md.append(text)
        md.append("\n---")
        md.append("\n*Automatically converted from PDF*\n")

        return "\n".join(md)

    def convert_pdf(self, pdf_path, output_path):
        """Convert single PDF to Markdown."""
        try:
            print(f"Converting: {pdf_path.name}")

            # Extract text
            text = self.extract_text(pdf_path)
            if not text or len(text.strip()) < 10:
                print(f"  WARNING: Little/no text extracted from {pdf_path.name}")
                return False

            # Create markdown
            markdown = self.create_markdown(text, pdf_path.name)

            # Save
            output_path.parent.mkdir(parents=True, exist_ok=True)
            with open(output_path, 'w', encoding='utf-8') as f:
                f.write(markdown)

            print(f"  ✓ Saved: {output_path}")
            return True

        except Exception as e:
            print(f"  ✗ FAILED: {e}")
            self.stats['errors'].append({'file': str(pdf_path), 'error': str(e)})
            return False

    def find_pdfs(self):
        """Find all PDF files."""
        return list(self.source_dir.rglob("*.pdf"))

    def convert_all(self, limit=None):
        """Convert all PDFs."""
        pdfs = self.find_pdfs()
        print(f"\nFound {len(pdfs)} PDF files")

        if limit:
            pdfs = pdfs[:limit]
            print(f"Limited to {limit} files for testing\n")

        self.stats['total'] = len(pdfs)

        for pdf in pdfs:
            rel_path = pdf.relative_to(self.source_dir)
            md_name = self.sanitize_filename(pdf.name)
            output_path = self.output_dir / rel_path.parent / md_name

            if self.convert_pdf(pdf, output_path):
                self.stats['success'] += 1
            else:
                self.stats['failed'] += 1

        return self.stats

    def create_index(self):
        """Create index file."""
        index_path = self.output_dir / "INDEX.md"

        with open(index_path, 'w', encoding='utf-8') as f:
            f.write("# DevOps Cloud Resources - Markdown Documentation\n\n")
            f.write(f"> Converted: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n\n")
            f.write("---\n\n")

            # Group by directory
            for subdir in sorted(self.output_dir.iterdir()):
                if subdir.is_dir():
                    f.write(f"\n## {subdir.name.replace('_', ' ').title()}\n\n")

                    for md_file in sorted(subdir.rglob("*.md")):
                        rel_path = md_file.relative_to(self.output_dir)
                        title = md_file.stem.replace('-', ' ').replace('_', ' ').title()
                        f.write(f"- [{title}]({rel_path})\n")

        print(f"\n✓ Index created: {index_path}")

    def print_stats(self):
        """Print statistics."""
        print("\n" + "="*60)
        print("CONVERSION STATISTICS")
        print("="*60)
        print(f"Total:      {self.stats['total']}")
        print(f"Success:    {self.stats['success']}")
        print(f"Failed:     {self.stats['failed']}")
        if self.stats['total'] > 0:
            rate = (self.stats['success'] / self.stats['total']) * 100
            print(f"Rate:       {rate:.1f}%")
        print("="*60 + "\n")


def main():
    """Main function."""
    import argparse

    parser = argparse.ArgumentParser(description='Convert PDFs to Markdown')
    parser.add_argument('--test', type=int, metavar='N', help='Test with N files')
    parser.add_argument('--source', default='resources', help='Source directory')
    parser.add_argument('--output', default='markdown_docs', help='Output directory')

    args = parser.parse_args()

    print("="*60)
    print("PDF to Markdown Converter")
    print("="*60)

    converter = SimplePDFConverter(args.source, args.output)
    converter.convert_all(limit=args.test)
    converter.create_index()
    converter.print_stats()


if __name__ == "__main__":
    main()
