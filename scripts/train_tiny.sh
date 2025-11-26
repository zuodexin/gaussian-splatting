#!/bin/bash

# CAD到3DGS训练脚本 - 针对CAD生成的合成数据优化
echo "🎯 Training 3DGS model for CAD-generated synthetic data..."

# 解析命令行参数
INPUT_DIR=""
OUTPUT_DIR=""
ITERATIONS=3000

while [[ $# -gt 0 ]]; do
    case $1 in
        --input)
            INPUT_DIR="$2"
            shift 2
            ;;
        --output)
            OUTPUT_DIR="$2"
            shift 2
            ;;
        --iterations)
            ITERATIONS="$2"
            shift 2
            ;;
        *)
            echo "未知参数: $1"
            echo "用法: $0 --input <输入目录> --output <输出目录> [--iterations <迭代次数>]"
            exit 1
            ;;
    esac
done

# 检查必需参数
if [[ -z "$INPUT_DIR" || -z "$OUTPUT_DIR" ]]; then
    echo "❌ 缺少必需参数"
    echo "用法: $0 --input <输入目录> --output <输出目录> [--iterations <迭代次数>]"
    echo ""
    echo "示例:"
    echo "  $0 --input data/nerf_format --output output/my_3dgs_model --iterations 3000"
    exit 1
fi

# 转换为绝对路径
INPUT_DIR=$(realpath "$INPUT_DIR")
OUTPUT_DIR=$(realpath "$OUTPUT_DIR")

echo "📁 输入数据: $INPUT_DIR"
echo "📂 输出目录: $OUTPUT_DIR" 
echo "🔄 训练迭代: $ITERATIONS"
echo ""

# 检查输入目录是否存在
if [[ ! -d "$INPUT_DIR" ]]; then
    echo "❌ 输入目录不存在: $INPUT_DIR"
    exit 1
fi

# 创建输出目录
mkdir -p "$OUTPUT_DIR"

echo "🚀 开始训练3DGS模型..."
echo "参数设置:"
echo "  - 针对合成数据优化的参数组合"
echo "  - SH度数: 1 (平衡质量与大小)"
echo "  - 白色背景 (适合CAD模型)"
echo "  - 较高的密集化阈值 (控制高斯点数量)"
echo ""

# 参数说明:
# -s: 输入数据集路径 (NeRF格式)
# --model_path: 模型输出保存路径  
# --iterations: 总训练迭代次数
# --eval: 启用评估模式
# -w: 使用白色背景 (适合CAD模型)
# --sh_degree: 球谐函数度数 (1=16个系数，平衡质量与模型大小)
# --densify_grad_threshold: 密集化梯度阈值，针对合成数据适当提高
# --percent_dense: 场景范围百分比
# --densify_until_iter: 密集化结束迭代数，约为总迭代数的2/3
# --opacity_reset_interval: 透明度重置间隔
# --densification_interval: 密集化检查间隔

python train.py \
    -s "$INPUT_DIR" \
    --model_path "$OUTPUT_DIR" \
    --iterations "$ITERATIONS" \
    --eval \
    -w \
    --sh_degree 1 \
    --densify_grad_threshold 0.0004 \
    --percent_dense 0.01 \
    --densify_until_iter $((ITERATIONS * 2 / 3)) \
    --opacity_reset_interval 500 \
    --densification_interval 200 \
    --image_extension .webp

TRAIN_EXIT_CODE=$?

if [[ $TRAIN_EXIT_CODE -eq 0 ]]; then
    echo ""
    echo "✅ 3DGS训练完成!"
    echo "📊 模型统计:"
    
    # 查找最新的点云文件
    LATEST_PLY=$(find "$OUTPUT_DIR/point_cloud" -name "point_cloud.ply" 2>/dev/null | sort -V | tail -1)
    
    if [[ -n "$LATEST_PLY" ]]; then
        echo "📁 点云文件: $LATEST_PLY"
        
        # 显示文件大小
        FILE_SIZE=$(du -h "$LATEST_PLY" 2>/dev/null | cut -f1)
        echo "📏 模型大小: $FILE_SIZE"
        
        # 统计高斯点数量
        GAUSSIAN_COUNT=$(head -20 "$LATEST_PLY" 2>/dev/null | grep "element vertex" | awk '{print $3}')
        if [[ -n "$GAUSSIAN_COUNT" ]]; then
            echo "🎯 高斯点数量: $GAUSSIAN_COUNT"
        fi
        
        echo ""
        echo "🎨 开始渲染训练结果..."
        echo "============================================"
        
        # 自动执行渲染
        python render.py -m "$OUTPUT_DIR" -w --image_extension .webp 2>/dev/null
        RENDER_EXIT_CODE=$?
        
        if [[ $RENDER_EXIT_CODE -eq 0 ]]; then
            echo "✅ 渲染完成!"
            
            # 检查渲染结果
            TRAIN_RENDERS_DIR="$OUTPUT_DIR/train/ours_$ITERATIONS/renders"
            TEST_RENDERS_DIR="$OUTPUT_DIR/test/ours_$ITERATIONS/renders"
            
            if [[ -d "$TRAIN_RENDERS_DIR" ]]; then
                TRAIN_COUNT=$(ls "$TRAIN_RENDERS_DIR"/*.png 2>/dev/null | wc -l)
                echo "📸 训练视角渲染: $TRAIN_COUNT 张图像"
                echo "📁 保存路径: $TRAIN_RENDERS_DIR"
            fi
            
            if [[ -d "$TEST_RENDERS_DIR" ]]; then
                TEST_COUNT=$(ls "$TEST_RENDERS_DIR"/*.png 2>/dev/null | wc -l)
                echo "🧪 测试视角渲染: $TEST_COUNT 张图像"
                echo "📁 保存路径: $TEST_RENDERS_DIR"
            fi
            
            echo ""
            echo "🖼️  渲染结果已保存，可以查看生成的图像："
            echo "  训练视角: $TRAIN_RENDERS_DIR"
            echo "  测试视角: $TEST_RENDERS_DIR"
        else
            echo "❌ 渲染失败 (退出码: $RENDER_EXIT_CODE)"
            echo "🎨 手动渲染命令:"
            echo "  cd $(dirname $(realpath $0))/.."
            echo "  python render.py -m \"$OUTPUT_DIR\" -w --image_extension .webp"
        fi
    else
        echo "⚠️  未找到点云文件，请检查训练过程"
    fi
    
    echo ""
    echo "📁 输出目录结构:"
    ls -la "$OUTPUT_DIR" 2>/dev/null || echo "  (输出目录为空)"
    
else
    echo ""
    echo "❌ 3DGS训练失败 (退出码: $TRAIN_EXIT_CODE)"
    echo "请检查输入数据格式和训练参数"
fi

exit $TRAIN_EXIT_CODE