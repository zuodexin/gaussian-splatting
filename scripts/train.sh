# python train.py -s data/nerf_example/nerf_synthetic/lego  --model_path output/lego --iterations 3000 --eval -w
# python render.py -m output/lego -w


python train.py -s data/gso/nerf  --model_path output/gso --iterations 10000 --eval -w --densify_grad_threshold 0.002
python render.py -m output/gso -w